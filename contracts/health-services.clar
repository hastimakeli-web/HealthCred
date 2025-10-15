;; Mobile Health Services Smart Contract
;; Manages healthcare providers and service offerings for the health credits system

;; Error constants
(define-constant ERR-NOT-AUTHORIZED u1)
(define-constant ERR-PROVIDER-NOT-FOUND u2)
(define-constant ERR-SERVICE-NOT-FOUND u3)
(define-constant ERR-INVALID-PRICE u4)
(define-constant ERR-SERVICE-UNAVAILABLE u5)
(define-constant ERR-PROVIDER-INACTIVE u6)
(define-constant ERR-INSUFFICIENT-CREDITS u7)
(define-constant ERR-INVALID-INPUT u8)
(define-constant ERR-ALREADY-REGISTERED u9)
(define-constant ERR-NOT-PROVIDER u10)
(define-constant ERR-SERVICE-ALREADY-EXISTS u11)
(define-constant ERR-TRANSFER-FAILED u12)
(define-constant ERR-INVALID-CATEGORY u13)

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-SERVICE-PRICE u5000000) ;; Maximum 50 credits per service
(define-constant MIN-SERVICE-PRICE u1000) ;; Minimum 0.01 credits per service
(define-constant PROVIDER-FEE-BASIS-POINTS u200) ;; 2% provider fee
(define-constant BASIS-POINTS-DIVISOR u10000)
(define-constant MAX-SERVICES-PER-PROVIDER u100)

;; Valid service categories
(define-constant CATEGORY-CONSULTATION "consultation")
(define-constant CATEGORY-DIAGNOSTIC "diagnostic")
(define-constant CATEGORY-DIGITAL "digital")
(define-constant CATEGORY-EMERGENCY "emergency")
(define-constant CATEGORY-PRESCRIPTION "prescription")

;; Data variables
(define-data-var next-provider-id uint u1)
(define-data-var next-service-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var total-providers uint u0)
(define-data-var active-providers uint u0)
(define-data-var total-services uint u0)
(define-data-var total-transactions uint u0)
(define-data-var provider-fee-rate uint PROVIDER-FEE-BASIS-POINTS)
(define-data-var system-active bool true)

;; Healthcare provider registry
(define-map providers
  uint ;; provider-id
  {
    owner: principal,
    name: (string-ascii 128),
    license-number: (string-ascii 64),
    specialties: (string-ascii 256),
    contact-info: (string-ascii 256),
    is-active: bool,
    is-approved: bool,
    registration-date: uint,
    total-services-provided: uint,
    total-earnings: uint,
    rating: uint, ;; Out of 100
    rating-count: uint
  }
)

;; Provider lookup by principal
(define-map provider-principals
  principal
  uint ;; provider-id
)

;; Service offerings
(define-map services
  uint ;; service-id
  {
    provider-id: uint,
    service-name: (string-ascii 128),
    description: (string-ascii 256),
    credit-cost: uint,
    category: (string-ascii 64),
    is-available: bool,
    times-purchased: uint,
    average-rating: uint,
    rating-count: uint,
    created-date: uint
  }
)

;; Service transactions
(define-map service-transactions
  uint ;; transaction-id
  {
    user: principal,
    provider-id: uint,
    service-id: uint,
    credits-used: uint,
    provider-fee: uint,
    service-date: uint,
    status: (string-ascii 32), ;; "pending", "completed", "cancelled", "refunded"
    rating: uint, ;; User rating 1-5 (0 = not rated)
    review: (string-ascii 256)
  }
)

;; Provider service count
(define-map provider-service-count
  uint ;; provider-id
  uint ;; count
)

;; User transaction history
(define-map user-transaction-history
  { user: principal, transaction-index: uint }
  uint ;; transaction-id
)

;; User transaction count
(define-map user-transaction-count
  principal
  uint
)

;; Provider earnings tracking
(define-map provider-earnings
  { provider-id: uint, period: uint }
  uint ;; earnings amount
)

;; Authorization helpers
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-system-active)
  (var-get system-active)
)

(define-private (is-provider (provider-id uint))
  (match (map-get? provider-principals tx-sender)
    id (is-eq id provider-id)
    false
  )
)

;; Input validation helpers
(define-private (is-valid-price (price uint))
  (and (>= price MIN-SERVICE-PRICE) (<= price MAX-SERVICE-PRICE))
)

(define-private (is-valid-category (category (string-ascii 64)))
  (or
    (is-eq category CATEGORY-CONSULTATION)
    (or
      (is-eq category CATEGORY-DIAGNOSTIC)
      (or
        (is-eq category CATEGORY-DIGITAL)
        (or
          (is-eq category CATEGORY-EMERGENCY)
          (is-eq category CATEGORY-PRESCRIPTION)
        )
      )
    )
  )
)

(define-private (is-valid-rating (rating uint))
  (and (>= rating u1) (<= rating u5))
)

;; Calculate provider fee
(define-private (calculate-provider-fee (credits uint))
  (/ (* credits (var-get provider-fee-rate)) BASIS-POINTS-DIVISOR)
)


;; Add user transaction to history
(define-private (add-user-transaction-history (user principal) (transaction-id uint))
  (let 
    (
      (count (default-to u0 (map-get? user-transaction-count user)))
    )
    (map-set user-transaction-count user (+ count u1))
    (map-set user-transaction-history
      { user: user, transaction-index: count }
      transaction-id
    )
  )
)

;; Update provider statistics
(define-private (update-provider-stats (provider-id uint) (earnings uint))
  (match (map-get? providers provider-id)
    provider
    (map-set providers provider-id
      (merge provider
        {
          total-services-provided: (+ (get total-services-provided provider) u1),
          total-earnings: (+ (get total-earnings provider) earnings)
        }
      )
    )
    false
  )
)

;; PUBLIC FUNCTIONS

;; Register as a healthcare provider
(define-public (register-provider 
  (name (string-ascii 128))
  (license-number (string-ascii 64))
  (specialties (string-ascii 256))
  (contact-info (string-ascii 256))
  )
  (let 
    (
      (provider-id (var-get next-provider-id))
      (registrant tx-sender)
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-NOT-AUTHORIZED))
    
    ;; Check if already registered
    (asserts! (is-none (map-get? provider-principals registrant)) (err ERR-ALREADY-REGISTERED))
    
    ;; Validate inputs
    (asserts! (> (len name) u0) (err ERR-INVALID-INPUT))
    (asserts! (> (len license-number) u0) (err ERR-INVALID-INPUT))
    
    ;; Create provider record
    (map-set providers provider-id
      {
        owner: registrant,
        name: name,
        license-number: license-number,
        specialties: specialties,
        contact-info: contact-info,
        is-active: false, ;; Starts inactive until approved
        is-approved: false,
        registration-date: stacks-block-height,
        total-services-provided: u0,
        total-earnings: u0,
        rating: u0,
        rating-count: u0
      }
    )
    
    ;; Create principal lookup
    (map-set provider-principals registrant provider-id)
    
    ;; Update counters
    (var-set next-provider-id (+ provider-id u1))
    (var-set total-providers (+ (var-get total-providers) u1))
    
    (ok {
      provider-id: provider-id,
      status: "registered-pending-approval"
    })
  )
)

;; Add a new service offering
(define-public (add-service
  (service-name (string-ascii 128))
  (description (string-ascii 256))
  (credit-cost uint)
  (category (string-ascii 64))
  )
  (let 
    (
      (service-id (var-get next-service-id))
      (provider-id (unwrap! (map-get? provider-principals tx-sender) (err ERR-NOT-PROVIDER)))
      (provider (unwrap! (map-get? providers provider-id) (err ERR-PROVIDER-NOT-FOUND)))
      (current-service-count (default-to u0 (map-get? provider-service-count provider-id)))
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-NOT-AUTHORIZED))
    
    ;; Check provider is active and approved
    (asserts! (get is-active provider) (err ERR-PROVIDER-INACTIVE))
    (asserts! (get is-approved provider) (err ERR-PROVIDER-INACTIVE))
    
    ;; Validate inputs
    (asserts! (> (len service-name) u0) (err ERR-INVALID-INPUT))
    (asserts! (is-valid-price credit-cost) (err ERR-INVALID-PRICE))
    (asserts! (is-valid-category category) (err ERR-INVALID-CATEGORY))
    (asserts! (<= current-service-count MAX-SERVICES-PER-PROVIDER) (err ERR-INVALID-INPUT))
    
    ;; Create service record
    (map-set services service-id
      {
        provider-id: provider-id,
        service-name: service-name,
        description: description,
        credit-cost: credit-cost,
        category: category,
        is-available: true,
        times-purchased: u0,
        average-rating: u0,
        rating-count: u0,
        created-date: stacks-block-height
      }
    )
    
    ;; Update counters
    (var-set next-service-id (+ service-id u1))
    (var-set total-services (+ (var-get total-services) u1))
    (map-set provider-service-count provider-id (+ current-service-count u1))
    
    (ok {
      service-id: service-id,
      provider-id: provider-id,
      status: "service-added"
    })
  )
)

;; Update service price
(define-public (update-service-price (service-id uint) (new-price uint))
  (let 
    (
      (service (unwrap! (map-get? services service-id) (err ERR-SERVICE-NOT-FOUND)))
      (provider-id (unwrap! (map-get? provider-principals tx-sender) (err ERR-NOT-PROVIDER)))
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-NOT-AUTHORIZED))
    
    ;; Check service belongs to provider
    (asserts! (is-eq (get provider-id service) provider-id) (err ERR-NOT-AUTHORIZED))
    
    ;; Validate price
    (asserts! (is-valid-price new-price) (err ERR-INVALID-PRICE))
    
    ;; Update service
    (map-set services service-id
      (merge service { credit-cost: new-price })
    )
    
    (ok true)
  )
)

;; Process service redemption (simplified - no actual credit contract call per requirements)
(define-public (redeem-service (service-id uint))
  (let 
    (
      (service (unwrap! (map-get? services service-id) (err ERR-SERVICE-NOT-FOUND)))
      (provider-id (get provider-id service))
      (provider (unwrap! (map-get? providers provider-id) (err ERR-PROVIDER-NOT-FOUND)))
      (transaction-id (var-get next-transaction-id))
      (credit-cost (get credit-cost service))
      (provider-fee (calculate-provider-fee credit-cost))
      (user tx-sender)
    )
    ;; Validate system state
    (asserts! (is-system-active) (err ERR-NOT-AUTHORIZED))
    
    ;; Check service is available
    (asserts! (get is-available service) (err ERR-SERVICE-UNAVAILABLE))
    
    ;; Check provider is active
    (asserts! (get is-active provider) (err ERR-PROVIDER-INACTIVE))
    
    ;; In a real implementation, we would call the health-credits contract here
    ;; to actually deduct credits from user's balance
    ;; For this standalone version, we'll simulate the transaction
    
    ;; Create transaction record
    (map-set service-transactions transaction-id
      {
        user: user,
        provider-id: provider-id,
        service-id: service-id,
        credits-used: credit-cost,
        provider-fee: provider-fee,
        service-date: stacks-block-height,
        status: "completed",
        rating: u0,
        review: ""
      }
    )
    
    ;; Update service statistics
    (map-set services service-id
      (merge service
        { times-purchased: (+ (get times-purchased service) u1) }
      )
    )
    
    ;; Update provider statistics
    (update-provider-stats provider-id (- credit-cost provider-fee))
    
    ;; Update counters
    (var-set next-transaction-id (+ transaction-id u1))
    (var-set total-transactions (+ (var-get total-transactions) u1))
    
    ;; Add to user history
    (add-user-transaction-history user transaction-id)
    
    (ok {
      transaction-id: transaction-id,
      credits-used: credit-cost,
      service-provider: (get name provider),
      service-name: (get service-name service)
    })
  )
)

;; Rate a completed service
(define-public (rate-service (transaction-id uint) (rating uint) (review (string-ascii 256)))
  (let 
    (
      (transaction (unwrap! (map-get? service-transactions transaction-id) (err ERR-SERVICE-NOT-FOUND)))
      (service-id (get service-id transaction))
      (service (unwrap! (map-get? services service-id) (err ERR-SERVICE-NOT-FOUND)))
      (provider-id (get provider-id transaction))
    )
    ;; Validate user is the transaction owner
    (asserts! (is-eq tx-sender (get user transaction)) (err ERR-NOT-AUTHORIZED))
    
    ;; Validate rating
    (asserts! (is-valid-rating rating) (err ERR-INVALID-INPUT))
    
    ;; Check transaction is completed and not already rated
    (asserts! (is-eq (get status transaction) "completed") (err ERR-INVALID-INPUT))
    (asserts! (is-eq (get rating transaction) u0) (err ERR-INVALID-INPUT))
    
    ;; Update transaction with rating
    (map-set service-transactions transaction-id
      (merge transaction {
        rating: rating,
        review: review
      })
    )
    
    ;; Update service rating
    (let 
      (
        (current-rating-count (get rating-count service))
        (current-average (get average-rating service))
        (new-rating-count (+ current-rating-count u1))
        (new-average (/ (+ (* current-average current-rating-count) (* rating u20)) new-rating-count))
      )
      (map-set services service-id
        (merge service {
          average-rating: new-average,
          rating-count: new-rating-count
        })
      )
    )
    
    (ok true)
  )
)

;; Admin function to approve provider
(define-public (approve-provider (provider-id uint))
  (match (map-get? providers provider-id)
    provider
    (begin
      ;; Only contract owner can approve
      (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
      
      ;; Update provider status
      (map-set providers provider-id
        (merge provider {
          is-approved: true,
          is-active: true
        })
      )
      
      ;; Update active provider count
      (var-set active-providers (+ (var-get active-providers) u1))
      
      (ok true)
    )
    (err ERR-PROVIDER-NOT-FOUND)
  )
)

;; Admin function to deactivate provider
(define-public (deactivate-provider (provider-id uint))
  (match (map-get? providers provider-id)
    provider
    (begin
      ;; Only contract owner can deactivate
      (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
      
      ;; Update provider status
      (map-set providers provider-id
        (merge provider { is-active: false })
      )
      
      ;; Update active provider count if was active
      (if (get is-active provider)
        (var-set active-providers (- (var-get active-providers) u1))
        true
      )
      
      (ok true)
    )
    (err ERR-PROVIDER-NOT-FOUND)
  )
)

;; Admin function to set system active state
(define-public (set-system-active (active bool))
  (begin
    (asserts! (is-contract-owner) (err ERR-NOT-AUTHORIZED))
    (var-set system-active active)
    (ok true)
  )
)

;; READ-ONLY FUNCTIONS

;; Get provider information
(define-read-only (get-provider-info (provider-id uint))
  (map-get? providers provider-id)
)

;; Get provider by principal
(define-read-only (get-provider-by-principal (provider-principal principal))
  (match (map-get? provider-principals provider-principal)
    provider-id (map-get? providers provider-id)
    none
  )
)

;; Get service information
(define-read-only (get-service-info (service-id uint))
  (map-get? services service-id)
)

;; Get transaction details
(define-read-only (get-transaction-info (transaction-id uint))
  (map-get? service-transactions transaction-id)
)

;; Get user transaction count
(define-read-only (get-user-transaction-count (user principal))
  (default-to u0 (map-get? user-transaction-count user))
)

;; Get user transaction by index
(define-read-only (get-user-transaction (user principal) (transaction-index uint))
  (match (map-get? user-transaction-history { user: user, transaction-index: transaction-index })
    transaction-id (map-get? service-transactions transaction-id)
    none
  )
)

;; Get provider service count
(define-read-only (get-provider-service-count (provider-id uint))
  (default-to u0 (map-get? provider-service-count provider-id))
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-providers: (var-get total-providers),
    active-providers: (var-get active-providers),
    total-services: (var-get total-services),
    total-transactions: (var-get total-transactions),
    provider-fee-rate: (var-get provider-fee-rate),
    system-active: (var-get system-active)
  }
)

;; Check if system is active
(define-read-only (get-system-active)
  (var-get system-active)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)

