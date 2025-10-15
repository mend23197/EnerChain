;; EnerChain - Energy Credits Contract
;; Manages renewable energy credit issuance, verification, and transfers

;; ========================================
;; DATA VARIABLES & CONSTANTS
;; ========================================

;; Contract owner (admin)
(define-data-var contract-owner principal tx-sender)

;; Credit counter for unique IDs
(define-data-var credit-counter uint u0)

;; Producer counter for unique IDs
(define-data-var producer-counter uint u0)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PRODUCER-NOT-FOUND (err u101))
(define-constant ERR-PRODUCER-NOT-VERIFIED (err u102))
(define-constant ERR-CREDIT-NOT-FOUND (err u103))
(define-constant ERR-NOT-CREDIT-OWNER (err u104))
(define-constant ERR-CREDIT-ALREADY-VERIFIED (err u105))
(define-constant ERR-INVALID-ENERGY-TYPE (err u106))
(define-constant ERR-INVALID-AMOUNT (err u107))
(define-constant ERR-PRODUCER-EXISTS (err u108))
(define-constant ERR-CREDIT-TRANSFERRED (err u109))

;; Energy types
(define-constant ENERGY-SOLAR "SOL")
(define-constant ENERGY-WIND "WIND")
(define-constant ENERGY-HYDRO "HYDRO")
(define-constant ENERGY-GEOTHERMAL "GEO")
(define-constant ENERGY-BIOMASS "BIO")

;; ========================================
;; DATA MAPS
;; ========================================

;; Renewable energy producers registry
(define-map energy-producers principal {
    producer-id: uint,
    name: (string-ascii 100),
    capacity-mwh: uint,
    energy-type: (string-ascii 10),
    verified: bool,
    registered-at: uint,
    total-credits-issued: uint
})

;; Energy credits with detailed metadata
(define-map energy-credits uint {
    producer: principal,
    owner: principal,
    energy-amount-kwh: uint,
    energy-type: (string-ascii 10),
    production-date: (string-ascii 20),
    region-code: uint,
    verified: bool,
    issued-at: uint,
    transferred: bool
})

;; Credit ownership tracking
(define-map credit-ownership {owner: principal, credit-id: uint} bool)

;; Producer credits count
(define-map producer-credits-count principal uint)

;; Owner credits count
(define-map owner-credits-count principal uint)

;; Verifier authorization
(define-map authorized-verifiers principal bool)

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

;; Authorize verifier
(define-public (authorize-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (map-set authorized-verifiers verifier true)
        (ok true)
    )
)

;; Revoke verifier authorization
(define-public (revoke-verifier (verifier principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (map-delete authorized-verifiers verifier)
        (ok true)
    )
)

;; ========================================
;; PRODUCER FUNCTIONS
;; ========================================

;; Register as energy producer
(define-public (register-producer
    (name (string-ascii 100))
    (capacity-mwh uint)
    (energy-type (string-ascii 10))
)
    (let
        (
            (current-counter (var-get producer-counter))
            (new-id (+ current-counter u1))
        )
        (asserts! (is-none (map-get? energy-producers tx-sender)) ERR-PRODUCER-EXISTS)
        (asserts! (is-valid-energy-type energy-type) ERR-INVALID-ENERGY-TYPE)
        (asserts! (> capacity-mwh u0) ERR-INVALID-AMOUNT)
        
        (map-set energy-producers tx-sender {
            producer-id: new-id,
            name: name,
            capacity-mwh: capacity-mwh,
            energy-type: energy-type,
            verified: false,
            registered-at: stacks-block-height,
            total-credits-issued: u0
        })
        (map-set producer-credits-count tx-sender u0)
        (var-set producer-counter new-id)
        (ok new-id)
    )
)

;; Mint energy credit (only verified producers)
(define-public (mint-energy-credit
    (energy-amount-kwh uint)
    (energy-type (string-ascii 10))
    (production-date (string-ascii 20))
    (region-code uint)
)
    (let
        (
            (current-counter (var-get credit-counter))
            (new-credit-id (+ current-counter u1))
            (producer-data (unwrap! (map-get? energy-producers tx-sender) ERR-PRODUCER-NOT-FOUND))
        )
        (asserts! (get verified producer-data) ERR-PRODUCER-NOT-VERIFIED)
        (asserts! (is-valid-energy-type energy-type) ERR-INVALID-ENERGY-TYPE)
        (asserts! (> energy-amount-kwh u0) ERR-INVALID-AMOUNT)
        
        ;; Create energy credit
        (map-set energy-credits new-credit-id {
            producer: tx-sender,
            owner: tx-sender,
            energy-amount-kwh: energy-amount-kwh,
            energy-type: energy-type,
            production-date: production-date,
            region-code: region-code,
            verified: false,
            issued-at: stacks-block-height,
            transferred: false
        })
        
        ;; Update ownership tracking
        (map-set credit-ownership {owner: tx-sender, credit-id: new-credit-id} true)
        
        ;; Update counters
        (var-set credit-counter new-credit-id)
        (map-set producer-credits-count tx-sender 
            (+ (default-to u0 (map-get? producer-credits-count tx-sender)) u1))
        (map-set owner-credits-count tx-sender 
            (+ (default-to u0 (map-get? owner-credits-count tx-sender)) u1))
        
        ;; Update producer stats
        (map-set energy-producers tx-sender (merge producer-data {
            total-credits-issued: (+ (get total-credits-issued producer-data) u1)
        }))
        
        (ok new-credit-id)
    )
)

;; ========================================
;; VERIFIER FUNCTIONS
;; ========================================

;; Verify producer (admin or authorized verifier)
(define-public (verify-producer (producer principal))
    (begin
        (asserts! (or 
            (is-eq tx-sender (var-get contract-owner))
            (default-to false (map-get? authorized-verifiers tx-sender))
        ) ERR-NOT-AUTHORIZED)
        
        (match (map-get? energy-producers producer)
            producer-data
                (begin
                    (map-set energy-producers producer (merge producer-data {
                        verified: true
                    }))
                    (ok true)
                )
            ERR-PRODUCER-NOT-FOUND
        )
    )
)

;; Verify energy credit (authorized verifier)
(define-public (verify-credit (credit-id uint))
    (begin
        (asserts! (or 
            (is-eq tx-sender (var-get contract-owner))
            (default-to false (map-get? authorized-verifiers tx-sender))
        ) ERR-NOT-AUTHORIZED)
        
        (match (map-get? energy-credits credit-id)
            credit-data
                (begin
                    (asserts! (not (get verified credit-data)) ERR-CREDIT-ALREADY-VERIFIED)
                    (map-set energy-credits credit-id (merge credit-data {
                        verified: true
                    }))
                    (ok true)
                )
            ERR-CREDIT-NOT-FOUND
        )
    )
)

;; ========================================
;; TRANSFER FUNCTIONS
;; ========================================

;; Transfer energy credit to another user
(define-public (transfer-credit (credit-id uint) (new-owner principal))
    (match (map-get? energy-credits credit-id)
        credit-data
            (begin
                (asserts! (is-eq tx-sender (get owner credit-data)) ERR-NOT-CREDIT-OWNER)
                
                ;; Update credit ownership
                (map-set energy-credits credit-id (merge credit-data {
                    owner: new-owner,
                    transferred: true
                }))
                
                ;; Update ownership tracking
                (map-delete credit-ownership {owner: tx-sender, credit-id: credit-id})
                (map-set credit-ownership {owner: new-owner, credit-id: credit-id} true)
                
                ;; Update owner counts
                (map-set owner-credits-count tx-sender 
                    (- (default-to u1 (map-get? owner-credits-count tx-sender)) u1))
                (map-set owner-credits-count new-owner 
                    (+ (default-to u0 (map-get? owner-credits-count new-owner)) u1))
                
                (ok true)
            )
        ERR-CREDIT-NOT-FOUND
    )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Get contract owner
(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

;; Get producer info
(define-read-only (get-producer (producer principal))
    (map-get? energy-producers producer)
)

;; Get energy credit info
(define-read-only (get-credit (credit-id uint))
    (map-get? energy-credits credit-id)
)

;; Check if user owns a specific credit
(define-read-only (owns-credit (owner principal) (credit-id uint))
    (default-to false (map-get? credit-ownership {owner: owner, credit-id: credit-id}))
)

;; Get producer credits count
(define-read-only (get-producer-credits-count (producer principal))
    (default-to u0 (map-get? producer-credits-count producer))
)

;; Get owner credits count
(define-read-only (get-owner-credits-count (owner principal))
    (default-to u0 (map-get? owner-credits-count owner))
)

;; Get total credits issued
(define-read-only (get-total-credits)
    (var-get credit-counter)
)

;; Get total producers
(define-read-only (get-total-producers)
    (var-get producer-counter)
)

;; Check if verifier is authorized
(define-read-only (is-authorized-verifier (verifier principal))
    (default-to false (map-get? authorized-verifiers verifier))
)

;; Check if energy type is valid
(define-read-only (is-valid-energy-type (energy-type (string-ascii 10)))
    (or
        (is-eq energy-type ENERGY-SOLAR)
        (or
            (is-eq energy-type ENERGY-WIND)
            (or
                (is-eq energy-type ENERGY-HYDRO)
                (or
                    (is-eq energy-type ENERGY-GEOTHERMAL)
                    (is-eq energy-type ENERGY-BIOMASS)
                )
            )
        )
    )
)

;; title: energy-credits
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

