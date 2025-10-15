;; EnerChain - Energy Marketplace Contract
;; Facilitates trading of renewable energy credits

;; ========================================
;; DATA VARIABLES & CONSTANTS
;; ========================================

;; Contract owner (admin)
(define-data-var contract-owner principal tx-sender)

;; Listing counter for unique IDs
(define-data-var listing-counter uint u0)

;; Transaction counter for unique IDs
(define-data-var transaction-counter uint u0)

;; Platform fee percentage (basis points, e.g., 250 = 2.5%)
(define-data-var platform-fee-bp uint u250)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-LISTING-NOT-FOUND (err u201))
(define-constant ERR-NOT-LISTING-OWNER (err u202))
(define-constant ERR-LISTING-EXPIRED (err u203))
(define-constant ERR-LISTING-INACTIVE (err u204))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u205))
(define-constant ERR-CANNOT-BUY-OWN-LISTING (err u206))
(define-constant ERR-INVALID-PRICE (err u207))
(define-constant ERR-INVALID-DURATION (err u208))
(define-constant ERR-TRANSFER-FAILED (err u209))
(define-constant ERR-LISTING-EXISTS (err u210))

;; Constants
(define-constant BASIS-POINTS u10000)
(define-constant MIN-LISTING-PRICE u1000000) ;; 0.01 STX in microSTX
(define-constant MAX-LISTING-DURATION u144000) ;; ~100 days in blocks
(define-constant MIN-LISTING-DURATION u144) ;; ~1 day in blocks

;; ========================================
;; DATA MAPS
;; ========================================

;; Active marketplace listings
(define-map marketplace-listings uint {
    seller: principal,
    credit-id: uint,
    price-ustx: uint,
    listed-at: uint,
    expires-at: uint,
    active: bool,
    energy-type: (string-ascii 10),
    energy-amount-kwh: uint
})

;; Credit to listing mapping (prevents duplicate listings)
(define-map credit-listings uint uint)

;; Transaction history
(define-map transactions uint {
    transaction-id: uint,
    listing-id: uint,
    seller: principal,
    buyer: principal,
    credit-id: uint,
    price-ustx: uint,
    platform-fee-ustx: uint,
    completed-at: uint
})

;; User listing counts
(define-map user-listing-counts principal uint)

;; User purchase counts
(define-map user-purchase-counts principal uint)

;; Platform revenue tracking
(define-map platform-revenue-by-block uint uint)

;; ========================================
;; ADMIN FUNCTIONS
;; ========================================

;; Transfer contract ownership
(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)
    )
)

;; Update platform fee
(define-public (set-platform-fee (new-fee-bp uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-fee-bp u1000) ERR-INVALID-PRICE) ;; Max 10% fee
        (var-set platform-fee-bp new-fee-bp)
        (ok true)
    )
)

;; ========================================
;; LISTING FUNCTIONS
;; ========================================

;; List energy credit for sale
(define-public (list-credit-for-sale
    (credit-id uint)
    (price-ustx uint)
    (duration-blocks uint)
    (energy-type (string-ascii 10))
    (energy-amount-kwh uint)
)
    (let
        (
            (current-counter (var-get listing-counter))
            (new-listing-id (+ current-counter u1))
            (expires-at (+ stacks-block-height duration-blocks))
        )
        ;; Validation
        (asserts! (>= price-ustx MIN-LISTING-PRICE) ERR-INVALID-PRICE)
        (asserts! (and (>= duration-blocks MIN-LISTING-DURATION) 
                      (<= duration-blocks MAX-LISTING-DURATION)) ERR-INVALID-DURATION)
        (asserts! (is-none (map-get? credit-listings credit-id)) ERR-LISTING-EXISTS)
        (asserts! (> energy-amount-kwh u0) ERR-INVALID-PRICE)
        
        ;; Create listing
        (map-set marketplace-listings new-listing-id {
            seller: tx-sender,
            credit-id: credit-id,
            price-ustx: price-ustx,
            listed-at: stacks-block-height,
            expires-at: expires-at,
            active: true,
            energy-type: energy-type,
            energy-amount-kwh: energy-amount-kwh
        })
        
        ;; Track credit listing
        (map-set credit-listings credit-id new-listing-id)
        
        ;; Update counters
        (var-set listing-counter new-listing-id)
        (map-set user-listing-counts tx-sender 
            (+ (default-to u0 (map-get? user-listing-counts tx-sender)) u1))
        
        (ok new-listing-id)
    )
)

;; Cancel listing
(define-public (cancel-listing (listing-id uint))
    (match (map-get? marketplace-listings listing-id)
        listing-data
            (begin
                (asserts! (is-eq tx-sender (get seller listing-data)) ERR-NOT-LISTING-OWNER)
                (asserts! (get active listing-data) ERR-LISTING-INACTIVE)
                
                ;; Deactivate listing
                (map-set marketplace-listings listing-id (merge listing-data {
                    active: false
                }))
                
                ;; Remove credit listing mapping
                (map-delete credit-listings (get credit-id listing-data))
                
                (ok true)
            )
        ERR-LISTING-NOT-FOUND
    )
)

;; Update listing price
(define-public (update-listing-price (listing-id uint) (new-price-ustx uint))
    (match (map-get? marketplace-listings listing-id)
        listing-data
            (begin
                (asserts! (is-eq tx-sender (get seller listing-data)) ERR-NOT-LISTING-OWNER)
                (asserts! (get active listing-data) ERR-LISTING-INACTIVE)
                (asserts! (< stacks-block-height (get expires-at listing-data)) ERR-LISTING-EXPIRED)
                (asserts! (>= new-price-ustx MIN-LISTING-PRICE) ERR-INVALID-PRICE)
                
                ;; Update price
                (map-set marketplace-listings listing-id (merge listing-data {
                    price-ustx: new-price-ustx
                }))
                
                (ok true)
            )
        ERR-LISTING-NOT-FOUND
    )
)

;; ========================================
;; PURCHASE FUNCTIONS
;; ========================================

;; Purchase energy credit
(define-public (purchase-credit (listing-id uint) (payment-amount uint))
    (match (map-get? marketplace-listings listing-id)
        listing-data
            (let
                (
                    (seller (get seller listing-data))
                    (price (get price-ustx listing-data))
                    (platform-fee (/ (* price (var-get platform-fee-bp)) BASIS-POINTS))
                    (seller-proceeds (- price platform-fee))
                    (current-tx-counter (var-get transaction-counter))
                    (new-tx-id (+ current-tx-counter u1))
                )
                ;; Validation
                (asserts! (get active listing-data) ERR-LISTING-INACTIVE)
                (asserts! (< stacks-block-height (get expires-at listing-data)) ERR-LISTING-EXPIRED)
                (asserts! (not (is-eq tx-sender seller)) ERR-CANNOT-BUY-OWN-LISTING)
                (asserts! (>= payment-amount price) ERR-INSUFFICIENT-PAYMENT)
                
                ;; Process payment to seller
                (unwrap! (stx-transfer? seller-proceeds tx-sender seller) ERR-TRANSFER-FAILED)
                
                ;; Process platform fee (if any)
                (if (> platform-fee u0)
                    (unwrap! (stx-transfer? platform-fee tx-sender (var-get contract-owner)) ERR-TRANSFER-FAILED)
                    true
                )
                
                ;; Record transaction
                (map-set transactions new-tx-id {
                    transaction-id: new-tx-id,
                    listing-id: listing-id,
                    seller: seller,
                    buyer: tx-sender,
                    credit-id: (get credit-id listing-data),
                    price-ustx: price,
                    platform-fee-ustx: platform-fee,
                    completed-at: stacks-block-height
                })
                
                ;; Deactivate listing
                (map-set marketplace-listings listing-id (merge listing-data {
                    active: false
                }))
                
                ;; Remove credit listing mapping
                (map-delete credit-listings (get credit-id listing-data))
                
                ;; Update counters
                (var-set transaction-counter new-tx-id)
                (map-set user-purchase-counts tx-sender 
                    (+ (default-to u0 (map-get? user-purchase-counts tx-sender)) u1))
                
                ;; Track platform revenue
                (map-set platform-revenue-by-block stacks-block-height
                    (+ (default-to u0 (map-get? platform-revenue-by-block stacks-block-height)) platform-fee))
                
                (ok {
                    transaction-id: new-tx-id,
                    credit-id: (get credit-id listing-data),
                    price-paid: price,
                    platform-fee: platform-fee
                })
            )
        ERR-LISTING-NOT-FOUND
    )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Get contract owner
(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

;; Get platform fee
(define-read-only (get-platform-fee-bp)
    (var-get platform-fee-bp)
)

;; Get listing details
(define-read-only (get-listing (listing-id uint))
    (map-get? marketplace-listings listing-id)
)

;; Get transaction details
(define-read-only (get-transaction (transaction-id uint))
    (map-get? transactions transaction-id)
)

;; Check if credit is listed
(define-read-only (get-credit-listing (credit-id uint))
    (map-get? credit-listings credit-id)
)

;; Get user listing count
(define-read-only (get-user-listing-count (user principal))
    (default-to u0 (map-get? user-listing-counts user))
)

;; Get user purchase count
(define-read-only (get-user-purchase-count (user principal))
    (default-to u0 (map-get? user-purchase-counts user))
)

;; Get total listings
(define-read-only (get-total-listings)
    (var-get listing-counter)
)

;; Get total transactions
(define-read-only (get-total-transactions)
    (var-get transaction-counter)
)

;; Check if listing is active and not expired
(define-read-only (is-listing-available (listing-id uint))
    (match (map-get? marketplace-listings listing-id)
        listing-data
            (and
                (get active listing-data)
                (< stacks-block-height (get expires-at listing-data))
            )
        false
    )
)

;; Calculate platform fee for a price
(define-read-only (calculate-platform-fee (price-ustx uint))
    (/ (* price-ustx (var-get platform-fee-bp)) BASIS-POINTS)
)

;; Get platform revenue for a block
(define-read-only (get-platform-revenue-by-block (target-block uint))
    (default-to u0 (map-get? platform-revenue-by-block target-block))
)

;; Get seller proceeds after platform fee
(define-read-only (calculate-seller-proceeds (price-ustx uint))
    (- price-ustx (calculate-platform-fee price-ustx))
)

;; title: energy-marketplace
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

