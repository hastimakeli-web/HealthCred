# Mobile Health Credits (HealthCred) 🏥

A decentralized prepaid health services system built on the Stacks blockchain. This project enables users to purchase health credits using STX tokens and redeem them for various health services from registered providers.

## Overview

The Mobile Health Credits system consists of two main smart contracts:

1. **health-credits.clar** - Core credit management contract for purchasing, transferring, and redeeming health credits
2. **health-services.clar** - Service provider management contract for registering providers and managing service offerings

## Features

### Core Credit Management Features
- **Purchase Health Credits**: Buy credits using STX tokens at configurable exchange rates
- **Credit Transfers**: Transfer credits between users (family sharing, gifts)
- **Credit Redemption**: Redeem credits for health services
- **Balance Management**: Track credit balances and transaction history
- **Emergency Credits**: Admin can issue emergency credits for critical situations

### Health Services Features
- **Provider Registration**: Healthcare providers can register and set their service prices
- **Service Catalog**: Manage different types of health services and their credit costs
- **Service Redemption**: Process service requests and deduct appropriate credits
- **Provider Payments**: Automatic STX payments to providers when services are redeemed
- **Service History**: Complete audit trail of all service transactions

## Smart Contract Architecture

### Health Credits Contract

The main credits contract manages:
- **Credit Balances**: Track health credits for each user
- **Purchase System**: Convert STX to health credits
- **Transfer Mechanism**: Allow credit sharing between users
- **Redemption Process**: Deduct credits for services
- **Admin Functions**: Emergency credit issuance and system management

### Health Services Contract

The services contract handles:
- **Provider Registry**: Registered healthcare providers and their details
- **Service Pricing**: Credit costs for different health services
- **Service Processing**: Handle service requests and provider payments
- **Transaction History**: Complete record of all service transactions

## Data Structures

### User Credit Account
```clarity
{
  balance: uint,
  total-purchased: uint,
  total-redeemed: uint,
  last-activity: uint,
  account-created: uint
}
```

### Health Service Provider
```clarity
{
  name: (string-ascii 128),
  license-number: (string-ascii 64),
  specialties: (string-ascii 256),
  contact-info: (string-ascii 256),
  is-active: bool,
  registration-date: uint,
  total-services-provided: uint
}
```

### Service Offering
```clarity
{
  service-name: (string-ascii 128),
  description: (string-ascii 256),
  credit-cost: uint,
  provider: principal,
  category: (string-ascii 64),
  is-available: bool
}
```

### Service Transaction
```clarity
{
  user: principal,
  provider: principal,
  service-id: uint,
  credits-used: uint,
  service-date: uint,
  status: (string-ascii 32)
}
```

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for testing)
- Stacks Wallet for mainnet deployment

### Installation

1. Clone the repository:
```bash
git clone <repository-url>
cd HealthCred
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

### Usage Examples

#### Purchasing Health Credits
```clarity
(contract-call? .health-credits purchase-credits u100000) ;; Purchase 1 credit for 0.1 STX
```

#### Transferring Credits
```clarity
(contract-call? .health-credits transfer-credits 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u5000) ;; Transfer 0.05 credits
```

#### Registering as Health Provider
```clarity
(contract-call? .health-services register-provider 
  "Dr. Smith Medical Clinic"
  "MD-12345"
  "General Practice, Family Medicine"
  "123 Health St, Medical City, contact@drsmith.com"
)
```

#### Adding a Service
```clarity
(contract-call? .health-services add-service
  "General Consultation"
  "30-minute consultation with certified physician"
  u50000  ;; 0.5 credits
  "Consultation"
)
```

#### Redeeming Service
```clarity
(contract-call? .health-services redeem-service u1) ;; Redeem service with ID 1
```

## Contract Functions

### Health Credits Functions

#### Public Functions
- `purchase-credits`: Buy health credits with STX tokens
- `transfer-credits`: Transfer credits to another user
- `redeem-credits`: Redeem credits for services (internal use)
- `emergency-credit-issue`: Admin function to issue emergency credits
- `set-credit-rate`: Admin function to set STX-to-credit exchange rate
- `pause-system`: Admin function to pause/unpause the system

#### Read-Only Functions
- `get-credit-balance`: Get user's current credit balance
- `get-account-info`: Get complete user account information
- `get-credit-rate`: Get current STX-to-credit exchange rate
- `get-system-stats`: Get overall system statistics
- `is-system-paused`: Check if system is paused

### Health Services Functions

#### Public Functions
- `register-provider`: Register as a healthcare provider
- `add-service`: Add a new service offering
- `update-service-price`: Change the credit cost of a service
- `redeem-service`: Process a service redemption
- `deactivate-provider`: Admin function to deactivate a provider
- `approve-provider`: Admin function to approve pending providers

#### Read-Only Functions
- `get-provider-info`: Get provider details
- `get-service-info`: Get service details and pricing
- `get-available-services`: Get all available services
- `get-provider-services`: Get all services by a specific provider
- `get-service-history`: Get service transaction history
- `get-provider-stats`: Get provider statistics

## Security Features

- **Access Control**: Only authorized users can perform sensitive operations
- **Input Validation**: All inputs are validated for correct format and ranges
- **Safe Arithmetic**: All mathematical operations use safe arithmetic functions
- **Emergency Controls**: Admin functions for system management and emergency situations
- **Provider Verification**: Multi-step provider registration and approval process

## Credit System

### Exchange Rate
- **Default Rate**: 100,000 micro-STX = 1 health credit (0.1 STX = 1 credit)
- **Adjustable**: Admin can modify rates based on market conditions
- **Minimum Purchase**: 0.01 STX minimum transaction

### Credit Usage
- **Consultation**: 0.5 credits (General), 1.0 credits (Specialist)
- **Lab Tests**: 0.3-2.0 credits depending on complexity
- **Telemedicine**: 0.3 credits per session
- **Prescriptions**: 0.1-0.5 credits depending on medication
- **Emergency Services**: 2.0-5.0 credits depending on severity

## Service Categories

1. **Consultations**
   - General Practice
   - Specialist Consultations
   - Mental Health Services

2. **Diagnostic Services**
   - Laboratory Tests
   - Imaging Services
   - Health Screenings

3. **Digital Health**
   - Telemedicine
   - Health Monitoring
   - Medication Management

4. **Emergency Services**
   - Urgent Care
   - Emergency Consultations
   - Crisis Support

## Testing

The project includes comprehensive tests for both contracts:

```bash
# Run all tests
clarinet test

# Run specific test file
clarinet test tests/health-credits_test.ts
```

## Deployment

### Local Development
```bash
clarinet integrate
```

### Testnet Deployment
1. Update `settings/Testnet.toml` with your configuration
2. Deploy using Clarinet or Hiro Platform

### Mainnet Deployment
1. Update `settings/Mainnet.toml` with production configuration
2. Deploy using Clarinet or Hiro Platform

## Economic Model

### Revenue Streams
- **Transaction Fees**: Small fee on credit purchases (1-2%)
- **Provider Fees**: Monthly subscription for healthcare providers
- **Premium Services**: Enhanced features for providers and users

### Cost Structure
- **Platform Maintenance**: System updates and security
- **Customer Support**: User and provider assistance
- **Compliance**: Healthcare regulation compliance

## Compliance & Privacy

### Healthcare Compliance
- **HIPAA Considerations**: No PHI stored on-chain
- **Provider Verification**: License verification process
- **Service Validation**: Ensure legitimate healthcare services

### Privacy Protection
- **Minimal Data**: Only necessary transaction data on-chain
- **User Anonymity**: Transactions linked to wallet addresses only
- **Provider Privacy**: Sensitive provider data handled off-chain

## Roadmap

- [ ] **Phase 1**: Core credit and service functionality
- [ ] **Phase 2**: Mobile app integration
- [ ] **Phase 3**: Insurance integration
- [ ] **Phase 4**: International expansion
- [ ] **Phase 5**: AI-powered health recommendations

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions and support:
- Email: support@healthcred.io
- Documentation: https://docs.healthcred.io
- Community: https://community.healthcred.io

## Disclaimer

This system is for prepaid health service credits only. It does not provide medical advice, diagnosis, or treatment. Always consult with qualified healthcare professionals for medical concerns.

---

Built with ❤️ for accessible and affordable healthcare worldwide.