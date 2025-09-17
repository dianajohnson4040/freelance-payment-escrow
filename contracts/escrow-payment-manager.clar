;; Escrow Payment Manager Smart Contract
;; Simplified version for demo - manages secure payments between clients and freelancers

(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))

;; Data variables
(define-data-var next-project-id uint u1)
(define-data-var total-escrowed uint u0)
(define-data-var platform-fee uint u250) ;; 2.5%

;; Project registry
(define-map projects
  { project-id: uint }
  {
    client: principal,
    freelancer: principal,
    amount: uint,
    status: uint, ;; 0=created, 1=funded, 2=completed
    title: (string-utf8 256),
    description: (string-utf8 1024)
  }
)

;; Payment history for tracking
(define-map payment-history
  { project-id: uint }
  {
    payment-timestamp: uint,
    amount-released: uint,
    platform-fee-taken: uint
  }
)

;; Milestone tracking
(define-map milestones
  { project-id: uint, milestone-number: uint }
  {
    description: (string-utf8 512),
    amount: uint,
    status: uint, ;; 0=pending, 1=completed, 2=paid
    completion-timestamp: (optional uint)
  }
)

;; Dispute management
(define-map disputes
  { project-id: uint }
  {
    initiator: principal,
    reason: (string-utf8 512),
    status: uint, ;; 0=open, 1=resolved
    resolution: (optional (string-utf8 256))
  }
)

;; User balances and earnings
(define-map user-stats
  { user: principal }
  {
    total-projects: uint,
    total-earned: uint,
    total-spent: uint,
    reputation-score: uint
  }
)

;; Create escrow project
(define-public (create-project
  (freelancer principal)
  (amount uint)
  (title (string-utf8 256))
  (description (string-utf8 1024))
)
  (let (
    (project-id (var-get next-project-id))
    (client tx-sender)
  )
    (asserts! (> amount u0) err-invalid-input)
    (asserts! (not (is-eq client freelancer)) err-invalid-input)
    (map-set projects
      { project-id: project-id }
      {
        client: client,
        freelancer: freelancer,
        amount: amount,
        status: u0,
        title: title,
        description: description
      }
    )
    (var-set next-project-id (+ project-id u1))
    (print { event: "project-created", id: project-id, client: client, freelancer: freelancer })
    (ok project-id)
  )
)

;; Fund project with STX
(define-public (fund-project (project-id uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    (client tx-sender)
    (amount (get amount project))
  )
    (asserts! (is-eq client (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) u0) err-invalid-input)
    (try! (stx-transfer? amount client (as-contract tx-sender)))
    (map-set projects
      { project-id: project-id }
      (merge project { status: u1 })
    )
    (var-set total-escrowed (+ (var-get total-escrowed) amount))
    (print { event: "project-funded", id: project-id, amount: amount })
    (ok true)
  )
)

;; Release payment to freelancer
(define-public (release-payment (project-id uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    (client tx-sender)
    (amount (get amount project))
    (fee (/ (* amount (var-get platform-fee)) u10000))
    (net-amount (- amount fee))
  )
    (asserts! (is-eq client (get client project)) err-unauthorized)
    (asserts! (is-eq (get status project) u1) err-invalid-input)
    (try! (as-contract (stx-transfer? net-amount tx-sender (get freelancer project))))
    (map-set projects
      { project-id: project-id }
      (merge project { status: u2 })
    )
    (map-set payment-history
      { project-id: project-id }
      {
        payment-timestamp: burn-block-height,
        amount-released: net-amount,
        platform-fee-taken: fee
      }
    )
    (var-set total-escrowed (- (var-get total-escrowed) amount))
    (print { event: "payment-released", id: project-id, amount: net-amount })
    (ok true)
  )
)

;; Create milestone for project
(define-public (create-milestone
  (project-id uint)
  (milestone-number uint)
  (description (string-utf8 512))
  (amount uint)
)
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    (client tx-sender)
  )
    (asserts! (is-eq client (get client project)) err-unauthorized)
    (map-set milestones
      { project-id: project-id, milestone-number: milestone-number }
      {
        description: description,
        amount: amount,
        status: u0,
        completion-timestamp: none
      }
    )
    (print { event: "milestone-created", project-id: project-id, milestone: milestone-number })
    (ok true)
  )
)

;; Submit dispute
(define-public (submit-dispute
  (project-id uint)
  (reason (string-utf8 512))
)
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    (initiator tx-sender)
  )
    (asserts! (or (is-eq initiator (get client project))
                  (is-eq initiator (get freelancer project))) err-unauthorized)
    (map-set disputes
      { project-id: project-id }
      {
        initiator: initiator,
        reason: reason,
        status: u0,
        resolution: none
      }
    )
    (print { event: "dispute-submitted", project-id: project-id })
    (ok true)
  )
)

;; Update user statistics
(define-public (update-user-stats (user principal) (earned uint))
  (let (
    (current-stats (default-to 
      { total-projects: u0, total-earned: u0, total-spent: u0, reputation-score: u100 }
      (map-get? user-stats { user: user })
    ))
  )
    (map-set user-stats
      { user: user }
      (merge current-stats {
        total-projects: (+ (get total-projects current-stats) u1),
        total-earned: (+ (get total-earned current-stats) earned),
        reputation-score: (if (<= (+ (get reputation-score current-stats) u5) u1000)
                             (+ (get reputation-score current-stats) u5)
                             u1000)
      })
    )
    (ok true)
  )
)

;; Get project details
(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

;; Get payment history
(define-read-only (get-payment-history (project-id uint))
  (map-get? payment-history { project-id: project-id })
)

;; Get milestone details
(define-read-only (get-milestone (project-id uint) (milestone-number uint))
  (map-get? milestones { project-id: project-id, milestone-number: milestone-number })
)

;; Get dispute details
(define-read-only (get-dispute (project-id uint))
  (map-get? disputes { project-id: project-id })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-projects: (- (var-get next-project-id) u1),
    total-escrowed: (var-get total-escrowed),
    platform-fee: (var-get platform-fee)
  }
)