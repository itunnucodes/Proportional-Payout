# Proportional Payment Distribution Contract

## Overview

A secure Clarity smart contract that distributes incoming STX and fungible token payments proportionally among multiple recipients based on their assigned shares. The contract implements a payment splitter pattern with whitelist functionality for approved tokens, emergency controls, and comprehensive security validations.

## Key Features

### Core Functionality
- Proportional distribution of STX payments among multiple recipients
- Support for fungible token distributions via trait implementation
- Share-based allocation system with configurable weights per recipient
- Automated calculation of pending payments based on cumulative receipts
- Individual and batch payment distribution capabilities

### Security Features
- Owner-only administrative functions
- Contract pause mechanism for emergency situations
- Token whitelist system to control accepted fungible tokens
- Comprehensive input validation on all public functions
- Safe arithmetic operations with overflow protection
- Emergency withdrawal capability for contract owner

### Management Capabilities
- Add, modify, and remove recipients dynamically
- Adjust share allocations for existing recipients
- Track payment history and released amounts per recipient
- Support for up to 100 concurrent recipients
- Individual share limits to prevent concentration

## Technical Specifications

### Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `maximum-shares-per-recipient` | 1,000,000 | Maximum shares assignable to a single recipient |
| `maximum-recipient-limit` | 100 | Maximum number of concurrent recipients |

### Error Codes

| Code | Name | Description |
|------|------|-------------|
| u100 | ERR-OWNER-ONLY | Function restricted to contract owner |
| u101 | ERR-INVALID-RECIPIENT | Invalid recipient address provided |
| u102 | ERR-INVALID-SHARE | Invalid share amount (zero or exceeds maximum) |
| u103 | ERR-RECIPIENT-EXISTS | Recipient already registered in contract |
| u104 | ERR-RECIPIENT-NOT-FOUND | Recipient address not found in registry |
| u105 | ERR-NO-PAYMENT-DUE | No pending payment available for recipient |
| u106 | ERR-INSUFFICIENT-BALANCE | Contract balance insufficient for operation |
| u107 | ERR-INVALID-AMOUNT | Invalid amount or arithmetic overflow detected |
| u108 | ERR-TRANSFER-FAILED | STX or token transfer operation failed |
| u109 | ERR-CONTRACT-PAUSED | Contract is paused, operation not permitted |
| u110 | ERR-INVALID-TOKEN | Token not whitelisted or invalid token contract |
| u111 | ERR-ZERO-TOTAL-SHARES | No shares allocated, distribution impossible |

## Contract Functions

### Read-Only Functions

#### get-recipient-details
```clarity
(get-recipient-details (recipient-address principal))
```
Returns detailed information about a specific recipient including shares, released amount, and active status.

#### calculate-pending-distribution
```clarity
(calculate-pending-distribution (recipient-address principal))
```
Calculates the pending STX payment amount for a recipient based on their share proportion and previously released amounts.

#### calculate-pending-token-distribution
```clarity
(calculate-pending-token-distribution (token-address principal) (recipient-address principal))
```
Calculates pending token payment for a specific token contract and recipient.

#### get-contract-summary
```clarity
(get-contract-summary)
```
Returns comprehensive contract state including total shares, total released, recipient count, contract balance, pause status, and owner.

#### verify-token-whitelist
```clarity
(verify-token-whitelist (token-address principal))
```
Checks if a token contract is whitelisted for distribution.

#### check-contract-paused-status
```clarity
(check-contract-paused-status)
```
Returns current pause state of the contract.

#### get-current-contract-balance
```clarity
(get-current-contract-balance)
```
Returns the current STX balance held by the contract.

### Administrative Functions

#### register-new-recipient
```clarity
(register-new-recipient (recipient-address principal) (allocated-shares uint))
```
Registers a new payment recipient with specified share allocation. Only callable by contract owner when not paused.

**Requirements:**
- Caller must be contract owner
- Contract must not be paused
- Recipient address must be valid and not already registered
- Share amount must be between 1 and maximum-shares-per-recipient
- Total recipient count must be below maximum-recipient-limit

#### modify-recipient-allocation
```clarity
(modify-recipient-allocation (recipient-address principal) (updated-shares uint))
```
Updates the share allocation for an existing recipient. Automatically recalculates total shares.

**Requirements:**
- Caller must be contract owner
- Contract must not be paused
- Recipient must exist
- New share amount must be valid

#### deregister-recipient
```clarity
(deregister-recipient (recipient-address principal))
```
Removes a recipient from the payment distribution. Automatically distributes any pending payments before removal.

**Requirements:**
- Caller must be contract owner
- Contract must not be paused
- Recipient must exist

#### authorize-token-contract
```clarity
(authorize-token-contract (token-address principal))
```
Adds a fungible token contract to the whitelist, enabling distributions of that token.

**Requirements:**
- Caller must be contract owner
- Token address must be a valid principal

#### revoke-token-authorization
```clarity
(revoke-token-authorization (token-address principal))
```
Removes a token contract from the whitelist.

**Requirements:**
- Caller must be contract owner
- Token must be currently whitelisted

#### toggle-contract-pause
```clarity
(toggle-contract-pause (pause-status bool))
```
Enables or disables the contract pause state for emergency situations.

**Requirements:**
- Caller must be contract owner

#### execute-emergency-withdrawal
```clarity
(execute-emergency-withdrawal (withdrawal-amount uint))
```
Allows contract owner to withdraw STX in emergency situations.

**Requirements:**
- Caller must be contract owner
- Withdrawal amount must not exceed contract balance

### Payment Functions

#### accept-incoming-payment
```clarity
(accept-incoming-payment)
```
Public function to accept incoming STX payments. Can be called by anyone when contract is not paused.

#### distribute-payment-to-recipient
```clarity
(distribute-payment-to-recipient (recipient-address principal))
```
Distributes pending STX payment to a specific recipient based on their share proportion.

**Requirements:**
- Contract must not be paused
- Recipient must exist and be active
- Pending amount must be greater than zero
- Contract must have sufficient balance

#### distribute-token-to-recipient
```clarity
(distribute-token-to-recipient (token-contract <fungible-token-trait>) (recipient-address principal))
```
Distributes pending token payment to a specific recipient for a whitelisted token.

**Requirements:**
- Contract must not be paused
- Recipient must exist and be active
- Token must be whitelisted
- Pending token amount must be greater than zero

#### distribute-all-pending-payments
```clarity
(distribute-all-pending-payments)
```
Batch distributes pending STX payments to all registered recipients in a single transaction.

**Requirements:**
- Contract must not be paused
- Total shares must be greater than zero

## Payment Distribution Model

### Share-Based Calculation

The contract uses a proportional distribution model based on shares:

```
Recipient Payment = (Total Received × Recipient Shares) / Total Shares - Already Released
```

### Cumulative Tracking

The contract tracks cumulative totals to ensure accurate distribution even when recipients are added or removed:

- Total received = Current balance + Total already released
- Each recipient's payment is calculated from total received, not just current balance
- Previously released amounts are subtracted to determine pending payments

### Example Scenario

If Recipient A has 30 shares, Recipient B has 70 shares (total 100 shares), and 1000 STX is received:
- Recipient A receives: (1000 × 30) / 100 = 300 STX
- Recipient B receives: (1000 × 70) / 100 = 700 STX