;; Business Trade Credit Network Smart Contract
;; A decentralized platform enabling verified businesses to issue, transfer, and redeem 
;; trade credits with built-in credit limits, expiration tracking, and relationship scoring

;; Error codes for access control and authorization
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1001))
(define-constant ERR-BUSINESS-NOT-VERIFIED (err u1007))
(define-constant ERR-SELF-CREDIT-PROHIBITED (err u1009))

;; Error codes for amount validation
(define-constant ERR-INVALID-AMOUNT (err u1002))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1004))
(define-constant ERR-CREDIT-LIMIT-EXCEEDED (err u1010))

;; Error codes for credit lifecycle
(define-constant ERR-CREDIT-NOT-FOUND (err u1003))
(define-constant ERR-CREDIT-EXPIRED (err u1005))
(define-constant ERR-CREDIT-ALREADY-REDEEMED (err u1006))
(define-constant ERR-INVALID-EXPIRY (err u1008))
(define-constant ERR-INVALID-CREDIT-ID (err u1013))

;; Error codes for input validation
(define-constant ERR-INVALID-PRINCIPAL (err u1011))
(define-constant ERR-INVALID-STRING (err u1012))

;; Contract administrator
(define-constant contract-owner tx-sender)

;; Maximum credit amount per transaction (10,000 STX equivalent in micro-STX)
(define-constant max-credit-amount u10000000000)

;; Default validity period for credits (180 days expressed in Bitcoin blocks)
;; Assuming ~10 min per block: 180 days * 24 hours * 6 blocks/hour = 25,920 blocks
(define-constant default-validity-period u25920)

;; State tracking for credit ID generation
(define-data-var next-available-credit-id uint u1)

;; Global counters for analytics
(define-data-var cumulative-credits-issued uint u0)
(define-data-var cumulative-credits-redeemed uint u0)

;; Tracks verification status and metadata for participating businesses
(define-map business-verification-registry
    principal 
    {
        is-verified: bool,
        verified-at-block: uint,
        registered-name: (string-ascii 100),
        creditworthiness-rating: uint
    }
)

;; Stores individual credit details with complete lifecycle information
(define-map credit-ledger
    uint 
    {
        credit-issuer: principal,
        credit-recipient: principal,
        credit-value: uint,
        creation-block: uint,
        expiration-block: uint,
        is-redeemed: bool,
        redemption-block: (optional uint),
        transaction-note: (string-ascii 500)
    }
)

;; Tracks outstanding credit obligations for each business
(define-map business-outstanding-balance principal uint)

;; Defines maximum credit a business can issue concurrently
(define-map business-credit-capacity principal uint)

;; Maintains bilateral trade relationships between businesses
(define-map bilateral-trade-history
    {creditor: principal, debtor: principal}
    {
        aggregate-credits-issued: uint,
        aggregate-credits-settled: uint,
        most-recent-transaction-block: uint,
        relationship-trust-rating: uint
    }
)

;; Retrieves verification details for a specific business
(define-read-only (get-business-verification-status (business-address principal))
    (map-get? business-verification-registry business-address)
)

;; Fetches complete information about a specific credit
(define-read-only (get-credit-details (credit-identifier uint))
    (map-get? credit-ledger credit-identifier)
)

;; Returns the total outstanding credits issued by a business
(define-read-only (get-outstanding-credit-balance (business-address principal))
    (default-to u0 (map-get? business-outstanding-balance business-address))
)

;; Returns the maximum credit capacity for a business
(define-read-only (get-business-credit-capacity (business-address principal))
    (default-to u0 (map-get? business-credit-capacity business-address))
)

;; Retrieves trade relationship statistics between two businesses
(define-read-only (get-bilateral-relationship-data (creditor-address principal) (debtor-address principal))
    (map-get? bilateral-trade-history {creditor: creditor-address, debtor: debtor-address})
)

;; Provides aggregate statistics for the entire contract
(define-read-only (get-platform-statistics)
    {
        total-credits-issued: (var-get cumulative-credits-issued),
        total-credits-redeemed: (var-get cumulative-credits-redeemed),
        next-credit-id: (var-get next-available-credit-id)
    }
)

;; Checks if a credit exists, is unredeemed, and has not expired
(define-read-only (validate-credit-status (credit-identifier uint))
    (match (map-get? credit-ledger credit-identifier)
        credit-information 
            (and 
                (not (get is-redeemed credit-information))
                (>= (get expiration-block credit-information) block-height)
            )
        false
    )
)

;; Internal helper to check business verification status
(define-private (check-business-verified (business-address principal))
    (match (map-get? business-verification-registry business-address)
        verification-record (get is-verified verification-record)
        false
    )
)

;; Validates that business name is not empty
(define-private (validate-business-name (name-string (string-ascii 100)))
    (> (len name-string) u0)
)

;; Validates memo field length (can be empty)
(define-private (validate-memo-field (memo-string (string-ascii 500)))
    (>= (len memo-string) u0)
)

;; Confirms a credit exists in the ledger
(define-private (verify-credit-exists (credit-identifier uint))
    (is-some (map-get? credit-ledger credit-identifier))
)

;; Validates principal address is not null or system address
(define-private (validate-principal-address (account-address principal))
    (and 
        (not (is-eq account-address (as-contract tx-sender)))
        (not (is-eq account-address 'SP000000000000000000002Q6VF78))
    )
)

;; Updates bilateral relationship metrics after credit issuance or redemption
(define-private (update-bilateral-relationship-metrics 
    (creditor-address principal) 
    (debtor-address principal) 
    (transaction-value uint) 
    (is-settlement bool))
    (let
        (
            (existing-relationship 
                (default-to 
                    {
                        aggregate-credits-issued: u0, 
                        aggregate-credits-settled: u0, 
                        most-recent-transaction-block: u0, 
                        relationship-trust-rating: u50
                    }
                    (map-get? bilateral-trade-history {creditor: creditor-address, debtor: debtor-address})
                )
            )
        )
        (map-set bilateral-trade-history 
            {creditor: creditor-address, debtor: debtor-address}
            {
                aggregate-credits-issued: (if is-settlement 
                    (get aggregate-credits-issued existing-relationship)
                    (+ (get aggregate-credits-issued existing-relationship) transaction-value)
                ),
                aggregate-credits-settled: (if is-settlement
                    (+ (get aggregate-credits-settled existing-relationship) transaction-value)
                    (get aggregate-credits-settled existing-relationship)
                ),
                most-recent-transaction-block: block-height,
                relationship-trust-rating: (let ((updated-rating (+ (get relationship-trust-rating existing-relationship) u1))) 
                    (if (<= updated-rating u100) updated-rating u100))
            }
        )
    )
)

;; Registers and verifies a business on the platform (owner only)
(define-public (register-verified-business 
    (business-address principal) 
    (business-name (string-ascii 100)) 
    (initial-capacity uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (validate-principal-address business-address) ERR-INVALID-PRINCIPAL)
        (asserts! (validate-business-name business-name) ERR-INVALID-STRING)
        (asserts! (<= initial-capacity max-credit-amount) ERR-INVALID-AMOUNT)
        (asserts! (> initial-capacity u0) ERR-INVALID-AMOUNT)
        
        (map-set business-verification-registry business-address
            {
                is-verified: true,
                verified-at-block: block-height,
                registered-name: business-name,
                creditworthiness-rating: u50
            }
        )
        (map-set business-credit-capacity business-address initial-capacity)
        (ok true)
    )
)

;; Adjusts the credit capacity for a verified business (owner only)
(define-public (adjust-business-credit-capacity (business-address principal) (updated-capacity uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (check-business-verified business-address) ERR-BUSINESS-NOT-VERIFIED)
        (asserts! (<= updated-capacity max-credit-amount) ERR-INVALID-AMOUNT)
        (asserts! (> updated-capacity u0) ERR-INVALID-AMOUNT)
        
        (map-set business-credit-capacity business-address updated-capacity)
        (ok true)
    )
)

;; Creates a new trade credit from issuer to recipient
(define-public (create-trade-credit 
    (recipient-address principal) 
    (credit-amount uint) 
    (validity-duration uint) 
    (memo-note (string-ascii 500)))
    (let
        (
            (new-credit-id (var-get next-available-credit-id))
            (issuer-capacity (get-business-credit-capacity tx-sender))
            (issuer-current-balance (get-outstanding-credit-balance tx-sender))
            (calculated-expiry (+ block-height (if (is-eq validity-duration u0) default-validity-period validity-duration)))
        )
        
        ;; Validate all preconditions
        (asserts! (check-business-verified tx-sender) ERR-BUSINESS-NOT-VERIFIED)
        (asserts! (check-business-verified recipient-address) ERR-BUSINESS-NOT-VERIFIED)
        (asserts! (not (is-eq tx-sender recipient-address)) ERR-SELF-CREDIT-PROHIBITED)
        (asserts! (> credit-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= credit-amount max-credit-amount) ERR-INVALID-AMOUNT)
        (asserts! (<= (+ issuer-current-balance credit-amount) issuer-capacity) ERR-CREDIT-LIMIT-EXCEEDED)
        (asserts! (> validity-duration u0) ERR-INVALID-EXPIRY)
        (asserts! (validate-memo-field memo-note) ERR-INVALID-STRING)
        
        ;; Record the new credit in the ledger
        (map-set credit-ledger new-credit-id
            {
                credit-issuer: tx-sender,
                credit-recipient: recipient-address,
                credit-value: credit-amount,
                creation-block: block-height,
                expiration-block: calculated-expiry,
                is-redeemed: false,
                redemption-block: none,
                transaction-note: memo-note
            }
        )
        
        ;; Increase issuer's outstanding balance
        (map-set business-outstanding-balance tx-sender (+ issuer-current-balance credit-amount))
        
        ;; Update relationship metrics
        (update-bilateral-relationship-metrics tx-sender recipient-address credit-amount false)
        
        ;; Increment global counters
        (var-set next-available-credit-id (+ new-credit-id u1))
        (var-set cumulative-credits-issued (+ (var-get cumulative-credits-issued) u1))
        
        (ok new-credit-id)
    )
)

;; Allows recipient to redeem a valid credit
(define-public (settle-trade-credit (credit-identifier uint))
    (begin
        (asserts! (verify-credit-exists credit-identifier) ERR-CREDIT-NOT-FOUND)
        (match (map-get? credit-ledger credit-identifier)
            credit-information
                (let
                    (
                        (creditor-address (get credit-issuer credit-information))
                        (debtor-address (get credit-recipient credit-information))
                        (settlement-amount (get credit-value credit-information))
                        (creditor-balance (get-outstanding-credit-balance creditor-address))
                    )
                    
                    ;; Validate redemption conditions
                    (asserts! (is-eq tx-sender debtor-address) ERR-UNAUTHORIZED-ACCESS)
                    (asserts! (not (get is-redeemed credit-information)) ERR-CREDIT-ALREADY-REDEEMED)
                    (asserts! (>= (get expiration-block credit-information) block-height) ERR-CREDIT-EXPIRED)
                    (asserts! (>= creditor-balance settlement-amount) ERR-INSUFFICIENT-BALANCE)
                    
                    ;; Mark credit as settled
                    (map-set credit-ledger credit-identifier
                        (merge credit-information {is-redeemed: true, redemption-block: (some block-height)})
                    )
                    
                    ;; Reduce issuer's outstanding balance
                    (map-set business-outstanding-balance creditor-address (- creditor-balance settlement-amount))
                    
                    ;; Update relationship metrics
                    (update-bilateral-relationship-metrics creditor-address debtor-address settlement-amount true)
                    
                    ;; Increment redemption counter
                    (var-set cumulative-credits-redeemed (+ (var-get cumulative-credits-redeemed) u1))
                    
                    (ok true)
                )
            ERR-CREDIT-NOT-FOUND
        )
    )
)

;; Enables credit recipient to transfer credit to another verified business
(define-public (transfer-credit-ownership 
    (credit-identifier uint) 
    (new-recipient-address principal) 
    (transfer-value uint))
    (begin
        (asserts! (verify-credit-exists credit-identifier) ERR-CREDIT-NOT-FOUND)
        (match (map-get? credit-ledger credit-identifier)
            credit-information
                (let
                    (
                        (original-value (get credit-value credit-information))
                        (residual-value (- original-value transfer-value))
                    )
                    
                    ;; Validate transfer conditions
                    (asserts! (is-eq tx-sender (get credit-recipient credit-information)) ERR-UNAUTHORIZED-ACCESS)
                    (asserts! (check-business-verified new-recipient-address) ERR-BUSINESS-NOT-VERIFIED)
                    (asserts! (not (is-eq tx-sender new-recipient-address)) ERR-SELF-CREDIT-PROHIBITED)
                    (asserts! (not (get is-redeemed credit-information)) ERR-CREDIT-ALREADY-REDEEMED)
                    (asserts! (>= (get expiration-block credit-information) block-height) ERR-CREDIT-EXPIRED)
                    (asserts! (> transfer-value u0) ERR-INVALID-AMOUNT)
                    (asserts! (<= transfer-value original-value) ERR-INVALID-AMOUNT)
                    
                    ;; Full transfer: reassign recipient
                    (if (is-eq transfer-value original-value)
                        (begin
                            (map-set credit-ledger credit-identifier
                                (merge credit-information {credit-recipient: new-recipient-address})
                            )
                            (ok credit-identifier)
                        )
                        ;; Partial transfer: split credit
                        (let
                            (
                                (split-credit-id (var-get next-available-credit-id))
                                (remaining-validity (- (get expiration-block credit-information) block-height))
                            )
                            
                            ;; Update original credit with reduced value
                            (map-set credit-ledger credit-identifier
                                (merge credit-information {credit-value: residual-value})
                            )
                            
                            ;; Create new credit for transferred portion
                            (map-set credit-ledger split-credit-id
                                {
                                    credit-issuer: (get credit-issuer credit-information),
                                    credit-recipient: new-recipient-address,
                                    credit-value: transfer-value,
                                    creation-block: block-height,
                                    expiration-block: (get expiration-block credit-information),
                                    is-redeemed: false,
                                    redemption-block: none,
                                    transaction-note: "Transferred credit"
                                }
                            )
                            
                            ;; Increment credit ID counter
                            (var-set next-available-credit-id (+ split-credit-id u1))
                            
                            (ok split-credit-id)
                        )
                    )
                )
            ERR-CREDIT-NOT-FOUND
        )
    )
)

;; Allows issuer to revoke an unredeemed credit
(define-public (revoke-issued-credit (credit-identifier uint))
    (begin
        (asserts! (verify-credit-exists credit-identifier) ERR-CREDIT-NOT-FOUND)
        (match (map-get? credit-ledger credit-identifier)
            credit-information
                (let
                    (
                        (creditor-address (get credit-issuer credit-information))
                        (revoked-amount (get credit-value credit-information))
                        (creditor-balance (get-outstanding-credit-balance creditor-address))
                    )
                    
                    ;; Validate revocation conditions
                    (asserts! (is-eq tx-sender creditor-address) ERR-UNAUTHORIZED-ACCESS)
                    (asserts! (not (get is-redeemed credit-information)) ERR-CREDIT-ALREADY-REDEEMED)
                    
                    ;; Mark credit as redeemed (effectively cancelled)
                    (map-set credit-ledger credit-identifier
                        (merge credit-information {is-redeemed: true, redemption-block: (some block-height)})
                    )
                    
                    ;; Return amount to issuer's available capacity
                    (map-set business-outstanding-balance creditor-address (- creditor-balance revoked-amount))
                    
                    (ok true)
                )
            ERR-CREDIT-NOT-FOUND
        )
    )
)