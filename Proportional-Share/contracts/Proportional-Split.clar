;; Proportional Payment Distribution Contract
;; A secure smart contract that distributes incoming STX and token payments proportionally among multiple recipients based on their assigned shares. Includes whitelist functionality for approved tokens, emergency controls, and comprehensive security validations.

(define-trait fungible-token-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-balance (principal) (response uint uint))
  )
)

(define-constant contract-owner tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-INVALID-RECIPIENT (err u101))
(define-constant ERR-INVALID-SHARE (err u102))
(define-constant ERR-RECIPIENT-EXISTS (err u103))
(define-constant ERR-RECIPIENT-NOT-FOUND (err u104))
(define-constant ERR-NO-PAYMENT-DUE (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-INVALID-AMOUNT (err u107))
(define-constant ERR-TRANSFER-FAILED (err u108))
(define-constant ERR-CONTRACT-PAUSED (err u109))
(define-constant ERR-INVALID-TOKEN (err u110))
(define-constant ERR-ZERO-TOTAL-SHARES (err u111))
(define-constant maximum-shares-per-recipient u1000000)
(define-constant maximum-recipient-limit u100)

(define-data-var is-contract-paused bool false)
(define-data-var total-payment-shares uint u0)
(define-data-var total-payments-released uint u0)
(define-data-var active-recipient-count uint u0)

(define-map payment-recipients principal {shares: uint, released: uint, active: bool})
(define-map recipient-index-registry uint principal)
(define-map token-payments-released {token: principal, recipient: principal} uint)
(define-map cumulative-token-releases principal uint)
(define-map whitelisted-token-contracts principal bool)

(define-read-only (get-recipient-details (recipient-address principal))
  (map-get? payment-recipients recipient-address)
)

(define-read-only (fetch-recipient-by-index (index uint))
  (map-get? recipient-index-registry index)
)

(define-read-only (get-total-payment-shares)
  (var-get total-payment-shares)
)

(define-read-only (get-cumulative-released-payments)
  (var-get total-payments-released)
)

(define-read-only (get-total-recipients)
  (var-get active-recipient-count)
)

(define-read-only (get-current-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (calculate-pending-distribution (recipient-address principal))
  (let (
    (recipient-info (unwrap! (map-get? payment-recipients recipient-address) u0))
    (cumulative-received (+ (get-current-contract-balance) (var-get total-payments-released)))
    (proportional-payment (if (is-eq (var-get total-payment-shares) u0) u0 (/ (* cumulative-received (get shares recipient-info)) (var-get total-payment-shares))))
  )
    (if (>= proportional-payment (get released recipient-info))
        (- proportional-payment (get released recipient-info))
        u0
    )
  )
)

(define-read-only (calculate-pending-token-distribution (token-address principal) (recipient-address principal))
  (let (
    (recipient-info (default-to {shares: u0, released: u0, active: false} (map-get? payment-recipients recipient-address)))
    (cumulative-token-received (default-to u0 (map-get? cumulative-token-releases token-address)))
    (proportional-token-payment (if (is-eq (var-get total-payment-shares) u0) u0 (/ (* cumulative-token-received (get shares recipient-info)) (var-get total-payment-shares))))
    (previously-released (default-to u0 (map-get? token-payments-released {token: token-address, recipient: recipient-address})))
  )
    (if (>= proportional-token-payment previously-released)
        (- proportional-token-payment previously-released)
        u0
    )
  )
)

(define-read-only (check-contract-paused-status)
  (var-get is-contract-paused)
)

(define-read-only (verify-token-whitelist (token-address principal))
  (default-to false (map-get? whitelisted-token-contracts token-address))
)

(define-read-only (get-recipients-list)
  (let (
    (count (var-get active-recipient-count))
  )
    (map fetch-recipient-by-index (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9))
  )
)

(define-read-only (get-contract-summary)
  {
    total-shares: (var-get total-payment-shares),
    total-released: (var-get total-payments-released),
    recipient-count: (var-get active-recipient-count),
    contract-balance: (get-current-contract-balance),
    is-paused: (var-get is-contract-paused),
    owner: contract-owner
  }
)

(define-private (validate-recipient-address (recipient-address principal))
  (and 
    (not (is-eq recipient-address (as-contract tx-sender)))
    (not (is-eq recipient-address contract-owner))
    (is-standard recipient-address)
  )
)

(define-private (validate-share-amount (shares uint))
  (and (> shares u0) (<= shares maximum-shares-per-recipient))
)

(define-private (check-recipient-capacity)
  (< (var-get active-recipient-count) maximum-recipient-limit)
)

(define-private (register-recipient-to-index (recipient-address principal))
  (let (
    (current-index (var-get active-recipient-count))
  )
    (asserts! (check-recipient-capacity) ERR-INVALID-RECIPIENT)
    (map-set recipient-index-registry current-index recipient-address)
    (var-set active-recipient-count (+ current-index u1))
    (ok true)
  )
)

(define-private (safe-addition (first-value uint) (second-value uint))
  (let ((sum (+ first-value second-value)))
    (asserts! (>= sum first-value) ERR-INVALID-AMOUNT)
    (ok sum)
  )
)

(define-private (safe-subtraction (first-value uint) (second-value uint))
  (if (>= first-value second-value)
    (ok (- first-value second-value))
    (err ERR-INVALID-AMOUNT)
  )
)

(define-private (process-individual-payment (recipient-index uint) (accumulator-response (response uint uint)))
  (match accumulator-response
    cumulative-amount (match (fetch-recipient-by-index recipient-index)
      recipient-found (match (distribute-payment-to-recipient recipient-found)
        payment-amount (ok (+ cumulative-amount payment-amount))
        error-result (ok cumulative-amount))
      (ok cumulative-amount))
    error-result (err error-result)
  )
)

(define-public (authorize-token-contract (token-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (is-standard token-address) ERR-INVALID-TOKEN)
    (map-set whitelisted-token-contracts token-address true)
    (ok true)
  )
)

(define-public (revoke-token-authorization (token-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (is-standard token-address) ERR-INVALID-TOKEN)
    (asserts! (is-some (map-get? whitelisted-token-contracts token-address)) ERR-INVALID-TOKEN)
    (map-delete whitelisted-token-contracts token-address)
    (ok true)
  )
)

(define-public (register-new-recipient (recipient-address principal) (allocated-shares uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (asserts! (validate-share-amount allocated-shares) ERR-INVALID-SHARE)
    (asserts! (is-none (map-get? payment-recipients recipient-address)) ERR-RECIPIENT-EXISTS)
    (asserts! (check-recipient-capacity) ERR-INVALID-RECIPIENT)
    (let ((updated-total-shares (unwrap! (safe-addition (var-get total-payment-shares) allocated-shares) ERR-INVALID-AMOUNT)))
      (map-set payment-recipients recipient-address {shares: allocated-shares, released: u0, active: true})
      (var-set total-payment-shares updated-total-shares)
      (unwrap! (register-recipient-to-index recipient-address) ERR-INVALID-RECIPIENT)
      (ok true)
    )
  )
)

(define-public (modify-recipient-allocation (recipient-address principal) (updated-shares uint))
  (let (
    (recipient-info (unwrap! (map-get? payment-recipients recipient-address) ERR-RECIPIENT-NOT-FOUND))
    (previous-shares (get shares recipient-info))
  )
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (asserts! (validate-share-amount updated-shares) ERR-INVALID-SHARE)
    (let (
      (shares-after-removal (unwrap! (safe-subtraction (var-get total-payment-shares) previous-shares) ERR-INVALID-AMOUNT))
      (updated-total-shares (unwrap! (safe-addition shares-after-removal updated-shares) ERR-INVALID-AMOUNT))
    )
      (var-set total-payment-shares updated-total-shares)
      (map-set payment-recipients recipient-address (merge recipient-info {shares: updated-shares}))
      (ok true)
    )
  )
)

(define-public (deregister-recipient (recipient-address principal))
  (let (
    (recipient-info (unwrap! (map-get? payment-recipients recipient-address) ERR-RECIPIENT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (try! (distribute-payment-to-recipient recipient-address))
    (let (
      (updated-total-shares (unwrap! (safe-subtraction (var-get total-payment-shares) (get shares recipient-info)) ERR-INVALID-AMOUNT))
    )
      (var-set total-payment-shares updated-total-shares)
      (map-delete payment-recipients recipient-address)
      (ok true)
    )
  )
)

(define-public (distribute-payment-to-recipient (recipient-address principal))
  (let (
    (recipient-info (unwrap! (map-get? payment-recipients recipient-address) ERR-RECIPIENT-NOT-FOUND))
    (pending-amount (calculate-pending-distribution recipient-address))
  )
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (asserts! (get active recipient-info) ERR-RECIPIENT-NOT-FOUND)
    (asserts! (> pending-amount u0) ERR-NO-PAYMENT-DUE)
    (asserts! (>= (get-current-contract-balance) pending-amount) ERR-INSUFFICIENT-BALANCE)
    (try! (as-contract (stx-transfer? pending-amount tx-sender recipient-address)))
    (let (
      (updated-recipient-released (unwrap! (safe-addition (get released recipient-info) pending-amount) ERR-INVALID-AMOUNT))
      (updated-total-released (unwrap! (safe-addition (var-get total-payments-released) pending-amount) ERR-INVALID-AMOUNT))
    )
      (map-set payment-recipients recipient-address (merge recipient-info {released: updated-recipient-released}))
      (var-set total-payments-released updated-total-released)
      (ok pending-amount)
    )
  )
)

(define-public (distribute-token-to-recipient (token-contract <fungible-token-trait>) (recipient-address principal))
  (let (
    (recipient-info (unwrap! (map-get? payment-recipients recipient-address) ERR-RECIPIENT-NOT-FOUND))
    (token-principal-address (contract-of token-contract))
  )
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (asserts! (get active recipient-info) ERR-RECIPIENT-NOT-FOUND)
    (asserts! (verify-token-whitelist token-principal-address) ERR-INVALID-TOKEN)
    (let (
      (token-balance-in-contract (unwrap! (contract-call? token-contract get-balance (as-contract tx-sender)) ERR-INVALID-TOKEN))
      (pending-token-amount (calculate-pending-token-distribution token-principal-address recipient-address))
      (previously-released-tokens (default-to u0 (map-get? token-payments-released {token: token-principal-address, recipient: recipient-address})))
    )
      (asserts! (> pending-token-amount u0) ERR-NO-PAYMENT-DUE)
      (try! (as-contract (contract-call? token-contract transfer pending-token-amount tx-sender recipient-address none)))
      (let (
        (updated-token-released (unwrap! (safe-addition previously-released-tokens pending-token-amount) ERR-INVALID-AMOUNT))
        (updated-cumulative-token-released (unwrap! (safe-addition (default-to u0 (map-get? cumulative-token-releases token-principal-address)) pending-token-amount) ERR-INVALID-AMOUNT))
      )
        (map-set token-payments-released {token: token-principal-address, recipient: recipient-address} updated-token-released)
        (map-set cumulative-token-releases token-principal-address updated-cumulative-token-released)
        (ok pending-token-amount)
      )
    )
  )
)

(define-public (distribute-all-pending-payments)
  (begin
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (> (var-get total-payment-shares) u0) ERR-ZERO-TOTAL-SHARES)
    (fold process-individual-payment (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9) (ok u0))
  )
)

(define-public (toggle-contract-pause (pause-status bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set is-contract-paused pause-status)
    (ok true)
  )
)

(define-public (execute-emergency-withdrawal (withdrawal-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (asserts! (<= withdrawal-amount (get-current-contract-balance)) ERR-INSUFFICIENT-BALANCE)
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender contract-owner)))
    (ok true)
  )
)

(define-public (accept-incoming-payment)
  (begin
    (asserts! (not (var-get is-contract-paused)) ERR-CONTRACT-PAUSED)
    (ok true)
  )
)