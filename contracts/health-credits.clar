;; Mobile Health Credits Smart Contract
;; Core contract for managing prepaid health service credits

;; Error constants
(define-constant ERR-NOT-AUTHORIZED u1)
(define-constant ERR-INSUFFICIENT-BALANCE u2)
(define-constant ERR-INVALID-AMOUNT u3)
(define-constant ERR-SYSTEM-PAUSED u4)
(define-constant ERR-TRANSFER-FAILED u5)
(define-constant ERR-ACCOUNT-NOT-FOUND u6)
(define-constant ERR-INVALID-RECIPIENT u7)
(define-constant ERR-SELF-TRANSFER u8)
(define-constant ERR-MINIMUM-PURCHASE u9)
(define-constant ERR-INVALID-RATE u10)

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MICRO-STX-PER-CREDIT u100000) ;; 0.1 STX = 1 credit (default rate)
(define-constant MIN-PURCHASE-AMOUNT u10000) ;; Minimum 0.01 STX purchase
(define-constant MAX-CREDITS-PER-PURCHASE u10000000) ;; Maximum 100 credits per purchase
(define-constant PLATFORM-FEE-BASIS-POINTS u150) ;; 1.5% platform fee
(define-constant BASIS-POINTS-DIVISOR u10000)
(define-constant MAX-TRANSFER-AMOUNT u1000000) ;; Maximum 10 credits per transfer

;; Data variables
(define-data-var credit-rate uint MICRO-STX-PER-CREDIT) ;; Adjustable exchange rate
(define-data-var total-credits-issued uint u0)
(define-data-var total-credits-redeemed uint u0)
(define-data-var total-stx-collected uint u0)
(define-data-var system-paused bool false)
(define-data-var emergency-mode bool false)
(define-data-var platform-fee-rate uint PLATFORM-FEE-BASIS-POINTS)

;; User credit accounts
(define-map user-accounts
  principal
  {
    balance: uint,
    total-purchased: uint,
    total-redeemed: uint,
    total-transferred-in: uint,
    total-transferred-out: uint,
    last-activity: uint,
    account-created: uint
  }
)

;; Purchase history
(define-map purchase-history
  { user: principal, purchase-index: uint }
  {
    stx-amount: uint,
    credits-received: uint,
    platform-fee: uint,
    purchase-date: uint,
    rate-used: uint
  }
)

;; Purchase counter for each user
(define-map user-purchase-count
  principal
  uint
)

;; Transfer history
(define-map transfer-history
  { transfer-id: uint }
  {
    from-user: principal,
    to-user: principal,
    amount: uint,
    transfer-date: uint,
    memo: (string-ascii 128)
  }
)

;; Transfer counter
(define-data-var next-transfer-id uint u1)

;; Emergency credit issuance records
(define-map emergency-credits
  { user: principal, emergency-index: uint }
  {
    amount: uint,
    reason: (string-ascii 256),
    issued-by: principal,
    issue-date: uint
  }
)

;; Emergency credit counter for each user
(define-map user-emergency-count
  principal
  uint
)

;; Authorization helpers
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-system-active)
  (not (var-get system-paused))
)

;; Input validation helpers
(define-private (is-valid-amount (amount uint))
  (and (> amount u0) (<= amount MAX-CREDITS-PER-PURCHASE))
)

(define-private (is-valid-stx-amount (amount uint))
  (>= amount MIN-PURCHASE-AMOUNT)
)

(define-private (is-valid-transfer-amount (amount uint))
  (and (> amount u0) (<= amount MAX-TRANSFER-AMOUNT))
)

;; Get user account or create default
(define-private (get-user-account-or-default (user principal))
  (default-to
    {
      balance: u0,
      total-purchased: u0,
      total-redeemed: u0,
      total-transferred-in: u0,
      total-transferred-out: u0,
      last-activity: u0,
      account-created: stacks-block-height
    }
    (map-get? user-accounts user)
  )
)

;; Calculate credits from STX amount
(define-private (calculate-credits-from-stx (stx-amount uint))
  (/ (* stx-amount u100000) (var-get credit-rate))
)

;; Calculate platform fee
(define-private (calculate-platform-fee (stx-amount uint))
  (/ (* stx-amount (var-get platform-fee-rate)) BASIS-POINTS-DIVISOR)
)

;; Update user account
(define-private (update-user-account (user principal) (account-data { balance: uint, total-purchased: uint, total-redeemed: uint, total-transferred-in: uint, total-transferred-out: uint, last-activity: uint, account-created: uint }))
  (map-set user-accounts user
    (merge account-data { last-activity: stacks-block-height })
  )
)

;; Add to purchase history
(define-private (add-purchase-history (user principal) (stx-amount uint) (credits uint) (fee uint) (rate uint))
  (let 
    (
      (purchase-count (default-to u0 (map-get? user-purchase-count user)))
      (new-count (+ purchase-count u1))
    )
    (map-set user-purchase-count user new-count)
    (map-set purchase-history
      { user: user, purchase-index: purchase-count }
      {
        stx-amount: stx-amount,
        credits-received: credits,
        platform-fee: fee,
        purchase-date: stacks-block-height,
        rate-used: rate
      }
    )
  )
)

;; Add to transfer history
(define-private (add-transfer-history (from-user principal) (to-user principal) (amount uint) (memo (string-ascii 128)))
  (let 
    (
      (transfer-id (var-get next-transfer-id))
    )
    (var-set next-transfer-id (+ transfer-id u1))
    (map-set transfer-history
      { transfer-id: transfer-id }
      {
        from-user: from-user,
        to-user: to-user,
        amount: amount,
        transfer-date: stacks-block-height,
        memo: memo
      }
    )
    transfer-id
  )
)

;; PUBLIC FUNCTIONS

;; Purchase health credits with STX
(define-public (purchase-credits (stx-amount uint))
  (let 
    (
      (buyer tx-sender)
      (platform-fee (calculate-platform-fee stx-amount))
      (net-stx (- stx-amount platform-fee))
      (credits-to-issue (calculate-credits-from-stx net-stx))
      (current-rate (var-get credit-rate))
      (user-account (get-user-account-or-default buyer))
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-SYSTEM-PAUSED))
    
    ;; Validate purchase amount
    (asserts! (is-valid-stx-amount stx-amount) (err ERR-MINIMUM-PURCHASE))
    (asserts! (is-valid-amount credits-to-issue) (err ERR-INVALID-AMOUNT))
    
    ;; Check user has sufficient STX
    (asserts! (>= (stx-get-balance buyer) stx-amount) (err ERR-INSUFFICIENT-BALANCE))
    
    ;; Transfer STX to contract (net amount) and platform fee to owner
    (unwrap! (stx-transfer? net-stx buyer (as-contract tx-sender)) (err ERR-TRANSFER-FAILED))
    (unwrap! (stx-transfer? platform-fee buyer CONTRACT-OWNER) (err ERR-TRANSFER-FAILED))
    
    ;; Update user account
    (update-user-account buyer
      (merge user-account
        {
          balance: (+ (get balance user-account) credits-to-issue),
          total-purchased: (+ (get total-purchased user-account) credits-to-issue)
        }
      )
    )
    
    ;; Update global statistics
    (var-set total-credits-issued (+ (var-get total-credits-issued) credits-to-issue))
    (var-set total-stx-collected (+ (var-get total-stx-collected) net-stx))
    
    ;; Add to purchase history
    (add-purchase-history buyer stx-amount credits-to-issue platform-fee current-rate)
    
    (ok {
      credits-purchased: credits-to-issue,
      stx-spent: stx-amount,
      platform-fee: platform-fee,
      new-balance: (+ (get balance user-account) credits-to-issue)
    })
  )
)

;; Transfer credits to another user
(define-public (transfer-credits (to-user principal) (amount uint) (memo (string-ascii 128)))
  (let 
    (
      (sender tx-sender)
      (sender-account (get-user-account-or-default sender))
      (recipient-account (get-user-account-or-default to-user))
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-SYSTEM-PAUSED))
    
    ;; Validate transfer
    (asserts! (is-valid-transfer-amount amount) (err ERR-INVALID-AMOUNT))
    (asserts! (not (is-eq sender to-user)) (err ERR-SELF-TRANSFER))
    (asserts! (>= (get balance sender-account) amount) (err ERR-INSUFFICIENT-BALANCE))
    
    ;; Update sender account
    (update-user-account sender
      (merge sender-account
        {
          balance: (- (get balance sender-account) amount),
          total-transferred-out: (+ (get total-transferred-out sender-account) amount)
        }
      )
    )
    
    ;; Update recipient account
    (update-user-account to-user
      (merge recipient-account
        {
          balance: (+ (get balance recipient-account) amount),
          total-transferred-in: (+ (get total-transferred-in recipient-account) amount)
        }
      )
    )
    
    ;; Add to transfer history
    (let ((transfer-id (add-transfer-history sender to-user amount memo)))
      (ok {
        transfer-id: transfer-id,
        from-balance: (- (get balance sender-account) amount),
        to-balance: (+ (get balance recipient-account) amount)
      })
    )
  )
)

;; Redeem credits for services (called by service contracts)
(define-public (redeem-credits (user principal) (amount uint) (service-info (string-ascii 128)))
  (let 
    (
      (user-account (unwrap! (map-get? user-accounts user) (err ERR-ACCOUNT-NOT-FOUND)))
    )
    ;; Only allow redemptions from authorized service contracts
    ;; In a full implementation, you'd check against a registry of authorized contracts
    
    ;; Validate redemption
    (asserts! (is-valid-amount amount) (err ERR-INVALID-AMOUNT))
    (asserts! (>= (get balance user-account) amount) (err ERR-INSUFFICIENT-BALANCE))
    
    ;; Update user account
    (update-user-account user
      (merge user-account
        {
          balance: (- (get balance user-account) amount),
          total-redeemed: (+ (get total-redeemed user-account) amount)
        }
      )
    )
    
    ;; Update global statistics
    (var-set total-credits-redeemed (+ (var-get total-credits-redeemed) amount))
    
    (ok {
      credits-redeemed: amount,
      remaining-balance: (- (get balance user-account) amount),
      service-info: service-info
    })
  )
)

;; Emergency credit issuance (admin only)
(define-public (emergency-issue-credits (recipient principal) (amount uint) (reason (string-ascii 256)))
  (let 
    (
      (recipient-account (get-user-account-or-default recipient))
      (emergency-count (default-to u0 (map-get? user-emergency-count recipient)))
    )
    ;; Only contract owner can issue emergency credits
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    
    ;; Validate amount
    (asserts! (is-valid-amount amount) (err ERR-INVALID-AMOUNT))
    
    ;; Update recipient account
    (update-user-account recipient
      (merge recipient-account
        {
          balance: (+ (get balance recipient-account) amount)
        }
      )
    )
    
    ;; Record emergency issuance
    (map-set user-emergency-count recipient (+ emergency-count u1))
    (map-set emergency-credits
      { user: recipient, emergency-index: emergency-count }
      {
        amount: amount,
        reason: reason,
        issued-by: tx-sender,
        issue-date: stacks-block-height
      }
    )
    
    ;; Update global statistics
    (var-set total-credits-issued (+ (var-get total-credits-issued) amount))
    
    (ok {
      recipient: recipient,
      credits-issued: amount,
      new-balance: (+ (get balance recipient-account) amount)
    })
  )
)

;; Set credit exchange rate (admin only)
(define-public (set-credit-rate (new-rate uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    (asserts! (> new-rate u0) (err ERR-INVALID-RATE))
    (asserts! (<= new-rate u1000000) (err ERR-INVALID-RATE)) ;; Max 10 STX per credit
    
    (var-set credit-rate new-rate)
    (ok true)
  )
)

;; Set platform fee rate (admin only)
(define-public (set-platform-fee (new-fee-bp uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    (asserts! (<= new-fee-bp u500) (err ERR-INVALID-RATE)) ;; Max 5% fee
    
    (var-set platform-fee-rate new-fee-bp)
    (ok true)
  )
)

;; Pause/unpause system (admin only)
(define-public (set-system-paused (paused bool))
  (begin
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    (var-set system-paused paused)
    (ok true)
  )
)

;; Emergency mode toggle (admin only)
(define-public (set-emergency-mode (emergency bool))
  (begin
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    (var-set emergency-mode emergency)
    (ok true)
  )
)

;; READ-ONLY FUNCTIONS

;; Get user's credit balance
(define-read-only (get-credit-balance (user principal))
  (get balance (get-user-account-or-default user))
)

;; Get complete user account information
(define-read-only (get-account-info (user principal))
  (map-get? user-accounts user)
)

;; Get current credit exchange rate
(define-read-only (get-credit-rate)
  (var-get credit-rate)
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Check if system is paused
(define-read-only (is-system-paused)
  (var-get system-paused)
)

;; Check if in emergency mode
(define-read-only (is-emergency-mode)
  (var-get emergency-mode)
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-credits-issued: (var-get total-credits-issued),
    total-credits-redeemed: (var-get total-credits-redeemed),
    total-stx-collected: (var-get total-stx-collected),
    active-credits: (- (var-get total-credits-issued) (var-get total-credits-redeemed)),
    current-rate: (var-get credit-rate),
    platform-fee-rate: (var-get platform-fee-rate),
    system-paused: (var-get system-paused),
    emergency-mode: (var-get emergency-mode)
  }
)

;; Get user purchase history count
(define-read-only (get-user-purchase-count (user principal))
  (default-to u0 (map-get? user-purchase-count user))
)

;; Get specific purchase from history
(define-read-only (get-purchase-history (user principal) (purchase-index uint))
  (map-get? purchase-history { user: user, purchase-index: purchase-index })
)

;; Get transfer details
(define-read-only (get-transfer-details (transfer-id uint))
  (map-get? transfer-history { transfer-id: transfer-id })
)

;; Get user emergency credit count
(define-read-only (get-user-emergency-count (user principal))
  (default-to u0 (map-get? user-emergency-count user))
)

;; Get emergency credit details
(define-read-only (get-emergency-credit-details (user principal) (emergency-index uint))
  (map-get? emergency-credits { user: user, emergency-index: emergency-index })
)

;; Calculate credits for STX amount
(define-read-only (calculate-credits (stx-amount uint))
  (let 
    (
      (platform-fee (calculate-platform-fee stx-amount))
      (net-stx (- stx-amount platform-fee))
    )
    {
      credits: (calculate-credits-from-stx net-stx),
      platform-fee: platform-fee,
      net-stx: net-stx
    }
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)

