;; Freelancer Reputation System Smart Contract
;; Tracks freelancer performance and client satisfaction ratings,
;; manages skill verification through completed project portfolios,
;; handles client feedback and comprehensive review systems,
;; processes reputation-based pricing recommendations, and maintains
;; transparent freelancer profiles with verified credentials.

;; =============================================================================
;; CONSTANTS
;; =============================================================================

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-not-found (err u401))
(define-constant err-already-exists (err u402))
(define-constant err-unauthorized (err u403))
(define-constant err-invalid-input (err u404))
(define-constant err-review-exists (err u405))
(define-constant err-skill-not-verified (err u406))
(define-constant err-insufficient-projects (err u407))
(define-constant err-rating-out-of-range (err u408))
(define-constant err-portfolio-full (err u409))

;; Skill verification levels
(define-constant skill-unverified u0)
(define-constant skill-basic u1)
(define-constant skill-intermediate u2)
(define-constant skill-advanced u3)
(define-constant skill-expert u4)

;; Review categories
(define-constant review-communication u1)
(define-constant review-quality u2)
(define-constant review-timeliness u3)
(define-constant review-professionalism u4)
(define-constant review-technical-skills u5)

;; Reputation tiers
(define-constant tier-newcomer u0)
(define-constant tier-rising u1)
(define-constant tier-established u2)
(define-constant tier-top-rated u3)
(define-constant tier-elite u4)

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var next-review-id uint u1)
(define-data-var next-skill-id uint u1)
(define-data-var next-portfolio-id uint u1)
(define-data-var minimum-reviews-for-tier uint u5)
(define-data-var total-registered-freelancers uint u0)
(define-data-var total-reviews-submitted uint u0)
(define-data-var skill-verification-fee uint u100000) ;; 0.1 STX

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Freelancer profiles and reputation scores
(define-map freelancer-profiles
  { freelancer-address: principal }
  {
    display-name: (string-utf8 128),
    bio: (string-utf8 512),
    profile-image-hash: (string-ascii 64),
    registration-timestamp: uint,
    total-projects: uint,
    completed-projects: uint,
    average-rating: uint, ;; out of 1000 (10.00 = 1000)
    total-earnings: uint,
    reputation-tier: uint,
    reputation-score: uint,
    response-rate: uint, ;; percentage
    on-time-delivery-rate: uint, ;; percentage
    is-verified: bool
  }
)

;; Client feedback and review system
(define-map project-reviews
  { review-id: uint }
  {
    project-id: uint,
    client: principal,
    freelancer: principal,
    overall-rating: uint, ;; 1-5 stars (multiplied by 100 for precision)
    communication-rating: uint,
    quality-rating: uint,
    timeliness-rating: uint,
    professionalism-rating: uint,
    review-text: (string-utf8 1024),
    review-timestamp: uint,
    would-hire-again: bool,
    helpful-votes: uint
  }
)

;; Skill verification and certification
(define-map freelancer-skills
  { freelancer-address: principal, skill-name: (string-ascii 64) }
  {
    skill-level: uint,
    verification-timestamp: uint,
    verifying-projects: (list 10 uint),
    assessment-score: uint,
    endorsement-count: uint,
    verification-status: uint
  }
)

;; Portfolio projects and showcases
(define-map portfolio-items
  { portfolio-id: uint }
  {
    freelancer: principal,
    project-id: uint,
    title: (string-utf8 256),
    description: (string-utf8 1024),
    category: (string-ascii 32),
    skills-demonstrated: (list 10 (string-ascii 64)),
    project-value: uint,
    completion-timestamp: uint,
    client-testimonial: (optional (string-utf8 512)),
    media-hashes: (list 5 (string-ascii 64)),
    is-featured: bool
  }
)

;; Reputation-based pricing recommendations
(define-map pricing-recommendations
  { freelancer-address: principal, skill-category: (string-ascii 32) }
  {
    recommended-hourly-rate: uint,
    market-rate-percentile: uint,
    rate-calculation-timestamp: uint,
    confidence-score: uint,
    comparison-data-points: uint
  }
)

;; Client feedback patterns and preferences
(define-map client-preferences
  { client-address: principal }
  {
    preferred-communication-style: (string-ascii 32),
    project-complexity-preference: uint,
    budget-range-preference: { min: uint, max: uint },
    timeline-flexibility: uint,
    quality-vs-speed-preference: uint, ;; 1-10 scale
    previous-freelancer-ratings: uint
  }
)

;; Skill endorsements from other freelancers
(define-map skill-endorsements
  { endorser: principal, endorsee: principal, skill: (string-ascii 64) }
  {
    endorsement-timestamp: uint,
    endorsement-strength: uint, ;; 1-5
    collaboration-project-id: (optional uint),
    endorsement-comment: (optional (string-utf8 256))
  }
)

;; Performance analytics and trends
(define-map performance-analytics
  { freelancer-address: principal, time-period: uint }
  {
    projects-completed: uint,
    average-project-value: uint,
    client-satisfaction-score: uint,
    revenue-generated: uint,
    skill-improvement-indicators: (list 5 uint),
    market-competitiveness-score: uint
  }
)

;; =============================================================================
;; PUBLIC FUNCTIONS
;; =============================================================================

;; Register freelancer profile
(define-public (register-freelancer
  (display-name (string-utf8 128))
  (bio (string-utf8 512))
  (profile-image-hash (string-ascii 64))
)
  (let (
    (freelancer tx-sender)
  )
    (asserts! (is-eq (map-get? freelancer-profiles { freelancer-address: freelancer }) none) err-already-exists)
    (asserts! (> (len display-name) u0) err-invalid-input)
    
    (map-set freelancer-profiles
      { freelancer-address: freelancer }
      {
        display-name: display-name,
        bio: bio,
        profile-image-hash: profile-image-hash,
        registration-timestamp: burn-block-height,
        total-projects: u0,
        completed-projects: u0,
        average-rating: u0,
        total-earnings: u0,
        reputation-tier: tier-newcomer,
        reputation-score: u100, ;; Starting score
        response-rate: u100,
        on-time-delivery-rate: u100,
        is-verified: false
      }
    )
    
    (var-set total-registered-freelancers (+ (var-get total-registered-freelancers) u1))
    
    (print { event: "freelancer-registered", freelancer: freelancer, name: display-name })
    (ok true)
  )
)

;; Submit project review and rating
(define-public (submit-review
  (project-id uint)
  (freelancer principal)
  (overall-rating uint)
  (communication-rating uint)
  (quality-rating uint)
  (timeliness-rating uint)
  (professionalism-rating uint)
  (review-text (string-utf8 1024))
  (would-hire-again bool)
)
  (let (
    (review-id (var-get next-review-id))
    (client tx-sender)
    (freelancer-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: freelancer }) err-not-found))
  )
    ;; Validate ratings are in range (1-5, stored as 100-500)
    (asserts! (and (>= overall-rating u100) (<= overall-rating u500)) err-rating-out-of-range)
    (asserts! (and (>= communication-rating u100) (<= communication-rating u500)) err-rating-out-of-range)
    (asserts! (and (>= quality-rating u100) (<= quality-rating u500)) err-rating-out-of-range)
    (asserts! (and (>= timeliness-rating u100) (<= timeliness-rating u500)) err-rating-out-of-range)
    (asserts! (and (>= professionalism-rating u100) (<= professionalism-rating u500)) err-rating-out-of-range)
    
    ;; Create review record
    (map-set project-reviews
      { review-id: review-id }
      {
        project-id: project-id,
        client: client,
        freelancer: freelancer,
        overall-rating: overall-rating,
        communication-rating: communication-rating,
        quality-rating: quality-rating,
        timeliness-rating: timeliness-rating,
        professionalism-rating: professionalism-rating,
        review-text: review-text,
        review-timestamp: burn-block-height,
        would-hire-again: would-hire-again,
        helpful-votes: u0
      }
    )
    
    ;; Update freelancer's reputation
    (try! (update-freelancer-reputation freelancer overall-rating))
    
    (var-set next-review-id (+ review-id u1))
    (var-set total-reviews-submitted (+ (var-get total-reviews-submitted) u1))
    
    (print { event: "review-submitted", review-id: review-id, freelancer: freelancer, rating: overall-rating })
    (ok review-id)
  )
)

;; Verify and add skill to freelancer profile
(define-public (verify-skill
  (skill-name (string-ascii 64))
  (skill-level uint)
  (assessment-score uint)
  (supporting-projects (list 10 uint))
)
  (let (
    (freelancer tx-sender)
    (freelancer-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: freelancer }) err-not-found))
  )
    (asserts! (<= skill-level skill-expert) err-invalid-input)
    (asserts! (<= assessment-score u100) err-invalid-input)
    (asserts! (>= (get completed-projects freelancer-profile) u1) err-insufficient-projects)
    
    ;; Pay skill verification fee
    (try! (stx-transfer? (var-get skill-verification-fee) freelancer (as-contract tx-sender)))
    
    (map-set freelancer-skills
      { freelancer-address: freelancer, skill-name: skill-name }
      {
        skill-level: skill-level,
        verification-timestamp: burn-block-height,
        verifying-projects: supporting-projects,
        assessment-score: assessment-score,
        endorsement-count: u0,
        verification-status: skill-basic
      }
    )
    
    (print { event: "skill-verified", freelancer: freelancer, skill: skill-name, level: skill-level })
    (ok true)
  )
)

;; Add project to portfolio
(define-public (add-portfolio-item
  (project-id uint)
  (title (string-utf8 256))
  (description (string-utf8 1024))
  (category (string-ascii 32))
  (skills-demonstrated (list 10 (string-ascii 64)))
  (project-value uint)
  (client-testimonial (optional (string-utf8 512)))
  (media-hashes (list 5 (string-ascii 64)))
)
  (let (
    (portfolio-id (var-get next-portfolio-id))
    (freelancer tx-sender)
    (freelancer-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: freelancer }) err-not-found))
  )
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> project-value u0) err-invalid-input)
    
    (map-set portfolio-items
      { portfolio-id: portfolio-id }
      {
        freelancer: freelancer,
        project-id: project-id,
        title: title,
        description: description,
        category: category,
        skills-demonstrated: skills-demonstrated,
        project-value: project-value,
        completion-timestamp: burn-block-height,
        client-testimonial: client-testimonial,
        media-hashes: media-hashes,
        is-featured: false
      }
    )
    
    (var-set next-portfolio-id (+ portfolio-id u1))
    
    (print { event: "portfolio-item-added", portfolio-id: portfolio-id, freelancer: freelancer })
    (ok portfolio-id)
  )
)

;; Endorse another freelancer's skill
(define-public (endorse-skill
  (endorsee principal)
  (skill (string-ascii 64))
  (endorsement-strength uint)
  (collaboration-project-id (optional uint))
  (endorsement-comment (optional (string-utf8 256)))
)
  (let (
    (endorser tx-sender)
    (endorser-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: endorser }) err-not-found))
    (endorsee-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: endorsee }) err-not-found))
  )
    (asserts! (not (is-eq endorser endorsee)) err-unauthorized)
    (asserts! (and (>= endorsement-strength u1) (<= endorsement-strength u5)) err-invalid-input)
    (asserts! (> (get completed-projects endorser-profile) u0) err-insufficient-projects)
    
    ;; Check if skill exists for endorsee
    (asserts! (is-some (map-get? freelancer-skills { freelancer-address: endorsee, skill-name: skill })) err-skill-not-verified)
    
    (map-set skill-endorsements
      { endorser: endorser, endorsee: endorsee, skill: skill }
      {
        endorsement-timestamp: burn-block-height,
        endorsement-strength: endorsement-strength,
        collaboration-project-id: collaboration-project-id,
        endorsement-comment: endorsement-comment
      }
    )
    
    ;; Update endorsement count for the skill
    (try! (increment-skill-endorsement-count endorsee skill))
    
    (print { event: "skill-endorsed", endorser: endorser, endorsee: endorsee, skill: skill })
    (ok true)
  )
)

;; Generate pricing recommendation
(define-public (update-pricing-recommendation
  (freelancer principal)
  (skill-category (string-ascii 32))
  (market-data-points uint)
)
  (let (
    (freelancer-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: freelancer }) err-not-found))
    (reputation-multiplier (calculate-reputation-multiplier (get reputation-score freelancer-profile)))
    (base-market-rate u5000) ;; $50/hour in cents
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only) ;; Only contract can update recommendations
    (asserts! (> market-data-points u0) err-invalid-input)
    
    (let (
      (recommended-rate (* base-market-rate reputation-multiplier))
      (percentile (calculate-market-percentile (get reputation-score freelancer-profile)))
      (confidence (if (> market-data-points u10) u90 u60))
    )
      (map-set pricing-recommendations
        { freelancer-address: freelancer, skill-category: skill-category }
        {
          recommended-hourly-rate: recommended-rate,
          market-rate-percentile: percentile,
          rate-calculation-timestamp: burn-block-height,
          confidence-score: confidence,
          comparison-data-points: market-data-points
        }
      )
      
      (print { event: "pricing-updated", freelancer: freelancer, rate: recommended-rate })
      (ok recommended-rate)
    )
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

;; Get freelancer profile
(define-read-only (get-freelancer-profile (freelancer-address principal))
  (map-get? freelancer-profiles { freelancer-address: freelancer-address })
)

;; Get project review
(define-read-only (get-project-review (review-id uint))
  (map-get? project-reviews { review-id: review-id })
)

;; Get freelancer skill
(define-read-only (get-freelancer-skill (freelancer-address principal) (skill-name (string-ascii 64)))
  (map-get? freelancer-skills { freelancer-address: freelancer-address, skill-name: skill-name })
)

;; Get portfolio item
(define-read-only (get-portfolio-item (portfolio-id uint))
  (map-get? portfolio-items { portfolio-id: portfolio-id })
)

;; Get pricing recommendation
(define-read-only (get-pricing-recommendation (freelancer-address principal) (skill-category (string-ascii 32)))
  (map-get? pricing-recommendations { freelancer-address: freelancer-address, skill-category: skill-category })
)

;; Get reputation system statistics
(define-read-only (get-reputation-stats)
  {
    total-freelancers: (var-get total-registered-freelancers),
    total-reviews: (var-get total-reviews-submitted),
    verification-fee: (var-get skill-verification-fee),
    minimum-reviews-for-tier: (var-get minimum-reviews-for-tier)
  }
)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

;; Update freelancer reputation based on new review
(define-private (update-freelancer-reputation (freelancer principal) (new-rating uint))
  (let (
    (current-profile (unwrap! (map-get? freelancer-profiles { freelancer-address: freelancer }) err-not-found))
    (current-avg (get average-rating current-profile))
    (total-reviews (+ (get completed-projects current-profile) u1))
    (new-avg (if (is-eq current-avg u0)
                 new-rating
                 (/ (+ (* current-avg (get completed-projects current-profile)) new-rating) total-reviews)))
  )
    (map-set freelancer-profiles
      { freelancer-address: freelancer }
      (merge current-profile {
        average-rating: new-avg,
        completed-projects: total-reviews,
        reputation-tier: (calculate-reputation-tier new-avg total-reviews)
      })
    )
    (ok true)
  )
)

;; Calculate reputation tier based on rating and project count
(define-private (calculate-reputation-tier (average-rating uint) (project-count uint))
  (if (and (>= average-rating u450) (>= project-count u50))
      tier-elite
      (if (and (>= average-rating u400) (>= project-count u20))
          tier-top-rated
          (if (and (>= average-rating u350) (>= project-count u10))
              tier-established
              (if (>= project-count u3)
                  tier-rising
                  tier-newcomer))))
)

;; Calculate reputation multiplier for pricing
(define-private (calculate-reputation-multiplier (reputation-score uint))
  (if (>= reputation-score u900)
      u150 ;; 1.5x multiplier for top freelancers
      (if (>= reputation-score u700)
          u125 ;; 1.25x multiplier
          (if (>= reputation-score u500)
              u110 ;; 1.1x multiplier
              u100))) ;; 1.0x base multiplier
)

;; Calculate market percentile based on reputation
(define-private (calculate-market-percentile (reputation-score uint))
  (if (>= reputation-score u900)
      u95
      (if (>= reputation-score u700)
          u80
          (if (>= reputation-score u500)
              u60
              u40)))
)

;; Increment endorsement count for a skill
(define-private (increment-skill-endorsement-count (freelancer principal) (skill (string-ascii 64)))
  (let (
    (current-skill (unwrap! (map-get? freelancer-skills { freelancer-address: freelancer, skill-name: skill }) err-not-found))
  )
    (map-set freelancer-skills
      { freelancer-address: freelancer, skill-name: skill }
      (merge current-skill {
        endorsement-count: (+ (get endorsement-count current-skill) u1)
      })
    )
    (ok true)
  )
)

