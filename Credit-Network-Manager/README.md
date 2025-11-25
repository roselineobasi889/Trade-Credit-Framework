# Business Trade Credit Network

A decentralized smart contract platform enabling verified businesses to issue, transfer, and redeem trade credits with built-in credit limits, expiration tracking, and relationship scoring.

## Overview

This smart contract implements a business-to-business trade credit system on the Stacks blockchain. It allows verified businesses to extend credit to one another, creating a decentralized network of trust and trade relationships. The system includes robust features for credit lifecycle management, bilateral relationship tracking, and platform-wide analytics.

## Key Features

- **Business Verification System**: Only verified businesses can participate in the network
- **Credit Issuance**: Businesses can issue trade credits to other verified businesses
- **Credit Limits**: Each business has a defined credit capacity to prevent over-extension
- **Expiration Tracking**: Credits have configurable validity periods with automatic expiration
- **Credit Redemption**: Recipients can settle credits when ready
- **Credit Transfers**: Credits can be transferred (fully or partially) to third parties
- **Credit Revocation**: Issuers can revoke unredeemed credits
- **Relationship Scoring**: Tracks bilateral trade history and trust ratings between businesses
- **Platform Analytics**: Global statistics on total credits issued and redeemed

## Contract Constants

### Maximum Limits
- **max-credit-amount**: 10,000 STX (10,000,000,000 micro-STX) per transaction
- **default-validity-period**: 25,920 blocks (approximately 180 days)

### Error Codes
- **ERR-UNAUTHORIZED-ACCESS** (u1001): Caller lacks required permissions
- **ERR-INVALID-AMOUNT** (u1002): Credit amount is invalid
- **ERR-CREDIT-NOT-FOUND** (u1003): Credit ID does not exist
- **ERR-INSUFFICIENT-BALANCE** (u1004): Issuer has insufficient outstanding balance
- **ERR-CREDIT-EXPIRED** (u1005): Credit has passed expiration date
- **ERR-CREDIT-ALREADY-REDEEMED** (u1006): Credit has already been settled
- **ERR-BUSINESS-NOT-VERIFIED** (u1007): Business is not verified on platform
- **ERR-INVALID-EXPIRY** (u1008): Invalid expiration period
- **ERR-SELF-CREDIT-PROHIBITED** (u1009): Cannot issue credit to self
- **ERR-CREDIT-LIMIT-EXCEEDED** (u1010): Would exceed credit capacity
- **ERR-INVALID-PRINCIPAL** (u1011): Invalid principal address
- **ERR-INVALID-STRING** (u1012): Invalid string input
- **ERR-INVALID-CREDIT-ID** (u1013): Invalid credit identifier

## Data Structures

### Business Verification Registry
Stores verification status and metadata for each business:
- **is-verified**: Boolean verification status
- **verified-at-block**: Block height when verified
- **registered-name**: Business name (max 100 characters)
- **creditworthiness-rating**: Rating score (0-100)

### Credit Ledger
Complete lifecycle information for each credit:
- **credit-issuer**: Principal address of issuer
- **credit-recipient**: Principal address of recipient
- **credit-value**: Amount in micro-STX
- **creation-block**: Block height when created
- **expiration-block**: Block height when expires
- **is-redeemed**: Redemption status
- **redemption-block**: Block height when redeemed (optional)
- **transaction-note**: Memo field (max 500 characters)

### Bilateral Trade History
Tracks relationships between business pairs:
- **aggregate-credits-issued**: Total credits issued in relationship
- **aggregate-credits-settled**: Total credits settled
- **most-recent-transaction-block**: Last transaction block
- **relationship-trust-rating**: Trust score (0-100)

## Public Functions

### Administrative Functions

#### register-verified-business
Registers and verifies a new business on the platform.

**Parameters:**
- `business-address` (principal): Address of business to verify
- `business-name` (string-ascii 100): Business name
- `initial-capacity` (uint): Initial credit capacity

**Access:** Contract owner only

**Returns:** `(ok true)` on success

#### adjust-business-credit-capacity
Updates the credit capacity for a verified business.

**Parameters:**
- `business-address` (principal): Business to update
- `updated-capacity` (uint): New credit capacity

**Access:** Contract owner only

**Returns:** `(ok true)` on success

### Core Credit Operations

#### create-trade-credit
Issues a new trade credit from caller to recipient.

**Parameters:**
- `recipient-address` (principal): Credit recipient
- `credit-amount` (uint): Credit value in micro-STX
- `validity-duration` (uint): Validity period in blocks
- `memo-note` (string-ascii 500): Transaction note

**Access:** Verified businesses only

**Returns:** `(ok credit-id)` with new credit identifier

**Requirements:**
- Both issuer and recipient must be verified
- Cannot issue credit to self
- Amount must be positive and not exceed max-credit-amount
- Total outstanding balance must not exceed credit capacity
- Validity duration must be positive

#### settle-trade-credit
Redeems a valid credit.

**Parameters:**
- `credit-identifier` (uint): Credit ID to redeem

**Access:** Credit recipient only

**Returns:** `(ok true)` on success

**Requirements:**
- Credit must exist and not be expired
- Credit must not already be redeemed
- Caller must be the credit recipient
- Issuer must have sufficient outstanding balance

#### transfer-credit-ownership
Transfers credit ownership to another verified business.

**Parameters:**
- `credit-identifier` (uint): Credit to transfer
- `new-recipient-address` (principal): New recipient
- `transfer-value` (uint): Amount to transfer

**Access:** Current credit recipient only

**Returns:** `(ok credit-id)` - original ID for full transfer, new ID for partial

**Requirements:**
- Caller must be current recipient
- New recipient must be verified
- Cannot transfer to self
- Credit must not be expired or redeemed
- Transfer amount must be positive and not exceed credit value

**Behavior:**
- Full transfer: Updates recipient in existing credit
- Partial transfer: Splits into two credits with proportional values

#### revoke-issued-credit
Cancels an unredeemed credit issued by the caller.

**Parameters:**
- `credit-identifier` (uint): Credit to revoke

**Access:** Credit issuer only

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be the original issuer
- Credit must not already be redeemed

## Read-Only Functions

### get-business-verification-status
Returns verification details for a business.

**Parameters:**
- `business-address` (principal)

**Returns:** Optional verification record

### get-credit-details
Retrieves complete information about a specific credit.

**Parameters:**
- `credit-identifier` (uint)

**Returns:** Optional credit record

### get-outstanding-credit-balance
Returns total outstanding credits issued by a business.

**Parameters:**
- `business-address` (principal)

**Returns:** Balance in micro-STX (defaults to 0)

### get-business-credit-capacity
Returns maximum credit capacity for a business.

**Parameters:**
- `business-address` (principal)

**Returns:** Capacity in micro-STX (defaults to 0)

### get-bilateral-relationship-data
Retrieves trade relationship statistics between two businesses.

**Parameters:**
- `creditor-address` (principal)
- `debtor-address` (principal)

**Returns:** Optional relationship record

### get-platform-statistics
Provides aggregate statistics for the entire platform.

**Returns:** Object with:
- `total-credits-issued`: Total number of credits created
- `total-credits-redeemed`: Total number of credits settled
- `next-credit-id`: Next available credit ID

### validate-credit-status
Checks if a credit is valid for redemption.

**Parameters:**
- `credit-identifier` (uint)

**Returns:** Boolean (true if unredeemed and not expired)

## Usage Example

### Setting Up Businesses

```clarity
;; Owner registers two businesses
(contract-call? .trade-credit register-verified-business 
    'SP2ABC... 
    "Acme Manufacturing" 
    u5000000000)  ;; 5,000 STX capacity

(contract-call? .trade-credit register-verified-business 
    'SP2XYZ... 
    "Widget Suppliers" 
    u3000000000)  ;; 3,000 STX capacity
```

### Issuing a Credit

```clarity
;; Acme issues 1,000 STX credit to Widget Suppliers
(contract-call? .trade-credit create-trade-credit
    'SP2XYZ...
    u1000000000  ;; 1,000 STX
    u8640        ;; 60 days validity
    "Payment for Q4 widget order #12345")
```

### Redeeming a Credit

```clarity
;; Widget Suppliers redeems the credit
(contract-call? .trade-credit settle-trade-credit u1)
```

### Transferring a Credit

```clarity
;; Widget Suppliers transfers 500 STX to another business
(contract-call? .trade-credit transfer-credit-ownership
    u1
    'SP2DEF...
    u500000000)  ;; Partial transfer
```

## Security Considerations

- **Access Control**: All functions verify caller permissions
- **Verification Required**: Only verified businesses can participate
- **Self-Credit Prevention**: Businesses cannot issue credits to themselves
- **Expiration Enforcement**: Expired credits cannot be redeemed
- **Double-Redemption Prevention**: Credits can only be redeemed once
- **Capacity Limits**: Prevents businesses from over-extending credit
- **Input Validation**: All inputs are validated before processing

## Best Practices

1. **Credit Capacity Management**: Set appropriate credit capacities based on business creditworthiness
2. **Validity Periods**: Use realistic validity periods based on typical payment terms
3. **Memo Notes**: Include clear descriptions for audit trail purposes
4. **Relationship Monitoring**: Track bilateral trade history to assess counterparty risk
5. **Regular Settlement**: Encourage timely credit redemption to maintain liquidity
6. **Capacity Adjustments**: Periodically review and adjust credit capacities based on performance