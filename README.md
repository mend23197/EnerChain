# EnerChain: Blockchain Energy Credits Marketplace

EnerChain is a decentralized marketplace for trading renewable energy credits (RECs) on the blockchain. The system enables renewable energy producers to mint verifiable energy credits and allows consumers to purchase these credits to offset their energy consumption or support clean energy initiatives.

## System Overview

EnerChain consists of two main smart contracts:

### 1. Energy Credits Contract (`energy-credits.clar`)
- **Credit Issuance**: Authorized energy producers can mint renewable energy credits
- **Credit Management**: Track credit metadata including energy type, production date, and verification status
- **Producer Registry**: Maintain a registry of verified renewable energy producers
- **Credit Verification**: Enable third-party verification of energy production claims
- **Transfer Functionality**: Basic credit transfer between accounts

### 2. Energy Marketplace Contract (`energy-marketplace.clar`)
- **Listing Management**: Energy credit holders can list credits for sale
- **Price Discovery**: Set asking prices for energy credits in STX tokens
- **Trading Engine**: Facilitate purchases between buyers and sellers
- **Order Book**: Maintain active listings with expiration times
- **Transaction History**: Track all marketplace transactions

## Key Features

### For Energy Producers
- Register as verified renewable energy producer
- Mint energy credits with detailed metadata (kWh, energy type, production date)
- List credits for sale on the marketplace
- Track production history and revenue

### For Energy Consumers
- Browse available energy credits by type and region
- Purchase credits to offset carbon footprint
- Verify the authenticity of energy credits
- Track owned credits and transaction history

### For Verifiers
- Validate energy production claims
- Update verification status of credits
- Maintain integrity of the energy credits system

## Energy Credit Types Supported

- Solar (SOL)
- Wind (WIND)  
- Hydro (HYDRO)
- Geothermal (GEO)
- Biomass (BIO)

## Technical Architecture

### Contract Design Principles
- **No Cross-Contract Calls**: Each contract operates independently
- **Simple State Management**: Clean data structures for credits and marketplace listings
- **Access Control**: Role-based permissions for producers and verifiers
- **Transparent Pricing**: All transactions recorded on-chain
- **Expirable Listings**: Marketplace listings have time-based expiration

### Data Structures
- Energy credits with unique IDs and comprehensive metadata
- Producer profiles with verification status and production capacity
- Marketplace listings with pricing and expiration logic
- Transaction history for audit trails

## Getting Started

### Development Setup
```bash
# Clone and setup
cd EnerChain
clarinet check  # Verify contract syntax

# Run tests
npm install
npm test
```

### Contract Deployment
The contracts can be deployed to Stacks testnet or mainnet using Clarinet's deployment tools.

### Usage Examples

#### Register as Energy Producer
```clarity
(register-producer "Solar Farm LLC" u1000000 "SOL")
```

#### Mint Energy Credits
```clarity
(mint-energy-credit u50000 "SOL" "2024-03-15" u1000)
```

#### List Credits for Sale
```clarity
(list-credit-for-sale u1 u100 u7200) ;; List credit #1 for 100 STX, expires in 7200 blocks
```

#### Purchase Energy Credits
```clarity
(purchase-credit u1 u100) ;; Purchase listing #1 for 100 STX
```

## Security Considerations

- Only verified producers can mint credits
- Credit verification prevents double-spending
- Marketplace escrow ensures secure transactions
- Time-based expiration prevents stale listings
- Access controls protect sensitive functions

## Future Enhancements

- Integration with IoT devices for automated credit generation
- Carbon offset calculations based on regional energy mix
- Batch trading for large-scale transactions
- Secondary market for credit derivatives
- Cross-chain bridge support for other blockchains

## License

MIT License - Feel free to use and modify for your renewable energy projects.

---

*EnerChain: Powering the transition to renewable energy through blockchain innovation.*