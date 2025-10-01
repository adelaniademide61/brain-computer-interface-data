;; Neural Vault Smart Contract
;; Privacy-preserving BCI data sharing platform for neuroscience research

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INVALID-PARAMS (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-CONSENT-REQUIRED (err u105))
(define-constant ERR-DATA-NOT-AVAILABLE (err u106))
(define-constant ERR-INVALID-RESEARCHER (err u107))
(define-constant ERR-ACCESS-EXPIRED (err u108))

;; Data consent status constants
(define-constant CONSENT-PENDING u0)
(define-constant CONSENT-GRANTED u1)
(define-constant CONSENT-REVOKED u2)
(define-constant CONSENT-EXPIRED u3)

;; Research access status constants
(define-constant ACCESS-REQUESTED u0)
(define-constant ACCESS-APPROVED u1)
(define-constant ACCESS-DENIED u2)
(define-constant ACCESS-EXPIRED u3)

;; Data Variables
(define-data-var next-data-id uint u1)
(define-data-var next-research-id uint u1)
(define-data-var platform-fee-rate uint u25) ;; 0.25% platform fee
(define-data-var base-data-reward uint u1000) ;; Base reward for data contribution
(define-data-var quality-bonus-multiplier uint u150) ;; 1.5x for high quality data
(define-data-var total-contributors uint u0)
(define-data-var total-researchers uint u0)
(define-data-var total-datasets uint u0)

;; Data Maps

;; BCI Data Registry
(define-map bci-datasets
  uint ;; data-id
  {
    contributor: principal,
    data-type: (string-ascii 32), ;; EEG, fMRI, ECoG, etc.
    data-hash: (buff 32), ;; IPFS hash of encrypted data
    metadata-hash: (buff 32), ;; Hash of anonymized metadata
    quality-score: uint, ;; 0-10000 (0-100.00%)
    session-duration: uint, ;; Duration in minutes
    participant-age: uint,
    participant-gender: (string-ascii 10),
    created-at: uint,
    consent-status: uint,
    consent-expiry: uint,
    access-count: uint,
    reward-earned: uint
  }
)

;; Data Contributor Profiles
(define-map data-contributors
  principal
  {
    total-contributions: uint,
    total-earnings: uint,
    reputation-score: uint,
    active-consents: uint,
    joined-at: uint,
    verified-identity: bool,
    privacy-settings: uint ;; Bitmap for privacy preferences
  }
)

;; Research Institution Registry
(define-map research-institutions
  principal
  {
    institution-name: (string-ascii 128),
    lead-researcher: (string-ascii 64),
    verification-status: bool,
    ethics-approval: bool,
    total-access-requests: uint,
    approved-requests: uint,
    current-subscriptions: uint,
    reputation-score: uint,
    registered-at: uint
  }
)

;; Research Access Requests
(define-map research-requests
  uint ;; request-id
  {
    researcher: principal,
    data-id: uint,
    request-purpose: (string-ascii 256),
    access-duration: uint, ;; Duration in days
    payment-amount: uint,
    status: uint,
    requested-at: uint,
    approved-at: uint,
    expires-at: uint,
    ethics-approval-hash: (buff 32)
  }
)

;; Research Consent Management
(define-map data-consent
  {data-id: uint, researcher: principal}
  {
    consent-given: bool,
    consent-timestamp: uint,
    consent-duration: uint,
    specific-permissions: uint, ;; Bitmap for specific data usage permissions
    withdrawal-notice: uint ;; Days notice for withdrawal
  }
)

;; Data Access Tracking
(define-map access-logs
  {data-id: uint, researcher: principal, timestamp: uint}
  {
    access-type: (string-ascii 32),
    data-subset: (string-ascii 64),
    computation-hash: (buff 32),
    result-published: bool
  }
)

;; Research Outcome Registry
(define-map research-outcomes
  uint ;; outcome-id
  {
    researcher: principal,
    data-contributors: (list 20 principal),
    publication-hash: (buff 32),
    patent-filed: bool,
    commercial-value: uint,
    contributor-rewards: uint,
    outcome-type: (string-ascii 32), ;; publication, patent, clinical-trial
    impact-score: uint
  }
)

;; Contributor Reward Pool
(define-map contributor-balances
  principal
  uint
)

;; Privacy-Preserving Statistics
(define-map anonymized-stats
  (string-ascii 32) ;; stat-type
  {
    total-count: uint,
    average-quality: uint,
    total-sessions: uint,
    age-distribution: (list 10 uint), ;; Age brackets
    gender-distribution: (list 3 uint) ;; M, F, Other
  }
)

;; Public Functions

;; Register as data contributor
(define-public (register-contributor (privacy-settings uint))
  (let
    (
      (current-data (map-get? data-contributors tx-sender))
    )
    (asserts! (is-none current-data) ERR-INVALID-PARAMS)
    
    (map-set data-contributors tx-sender
      {
        total-contributions: u0,
        total-earnings: u0,
        reputation-score: u5000, ;; Start with 50.00 score
        active-consents: u0,
        joined-at: stacks-block-height,
        verified-identity: false,
        privacy-settings: privacy-settings
      }
    )
    
    (var-set total-contributors (+ (var-get total-contributors) u1))
    (ok true)
  )
)

;; Submit BCI data for research
(define-public (submit-bci-data (data-type (string-ascii 32)) (data-hash (buff 32)) (metadata-hash (buff 32))
                               (quality-score uint) (session-duration uint) (participant-age uint) 
                               (participant-gender (string-ascii 10)) (consent-duration uint))
  (let
    (
      (data-id (var-get next-data-id))
      (contributor (unwrap! (map-get? data-contributors tx-sender) ERR-UNAUTHORIZED))
      (base-reward (var-get base-data-reward))
      (quality-multiplier (if (>= quality-score u8000) (var-get quality-bonus-multiplier) u100))
      (total-reward (/ (* base-reward quality-multiplier) u100))
    )
    (asserts! (and (> quality-score u0) (<= quality-score u10000)) ERR-INVALID-PARAMS)
    (asserts! (> session-duration u0) ERR-INVALID-PARAMS)
    (asserts! (and (>= participant-age u18) (<= participant-age u100)) ERR-INVALID-PARAMS)
    (asserts! (> consent-duration u0) ERR-INVALID-PARAMS)
    
    ;; Store BCI dataset
    (map-set bci-datasets data-id
      {
        contributor: tx-sender,
        data-type: data-type,
        data-hash: data-hash,
        metadata-hash: metadata-hash,
        quality-score: quality-score,
        session-duration: session-duration,
        participant-age: participant-age,
        participant-gender: participant-gender,
        created-at: stacks-block-height,
        consent-status: CONSENT-GRANTED,
        consent-expiry: (+ stacks-block-height consent-duration),
        access-count: u0,
        reward-earned: u0
      }
    )
    
    ;; Update contributor profile
    (map-set data-contributors tx-sender
      (merge contributor {
        total-contributions: (+ (get total-contributions contributor) u1),
        active-consents: (+ (get active-consents contributor) u1)
      })
    )
    
    ;; Reward contributor
    (let
      (
        (current-balance (default-to u0 (map-get? contributor-balances tx-sender)))
      )
      (map-set contributor-balances tx-sender (+ current-balance total-reward))
    )
    
    (var-set next-data-id (+ data-id u1))
    (var-set total-datasets (+ (var-get total-datasets) u1))
    (ok data-id)
  )
)

;; Register research institution
(define-public (register-research-institution (institution-name (string-ascii 128)) (lead-researcher (string-ascii 64)))
  (let
    (
      (current-institution (map-get? research-institutions tx-sender))
    )
    (asserts! (is-none current-institution) ERR-INVALID-PARAMS)
    
    (map-set research-institutions tx-sender
      {
        institution-name: institution-name,
        lead-researcher: lead-researcher,
        verification-status: false,
        ethics-approval: false,
        total-access-requests: u0,
        approved-requests: u0,
        current-subscriptions: u0,
        reputation-score: u5000,
        registered-at: stacks-block-height
      }
    )
    
    (var-set total-researchers (+ (var-get total-researchers) u1))
    (ok true)
  )
)

;; Request access to BCI data for research
(define-public (request-data-access (data-id uint) (request-purpose (string-ascii 256)) 
                                   (access-duration uint) (ethics-approval-hash (buff 32)))
  (let
    (
      (request-id (var-get next-research-id))
      (dataset (unwrap! (map-get? bci-datasets data-id) ERR-NOT-FOUND))
      (institution (unwrap! (map-get? research-institutions tx-sender) ERR-INVALID-RESEARCHER))
      (access-fee (* u100 access-duration)) ;; 100 tokens per day
    )
    (asserts! (get verification-status institution) ERR-UNAUTHORIZED)
    (asserts! (get ethics-approval institution) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get consent-status dataset) CONSENT-GRANTED) ERR-CONSENT-REQUIRED)
    (asserts! (> (get consent-expiry dataset) stacks-block-height) ERR-CONSENT-REQUIRED)
    (asserts! (> access-duration u0) ERR-INVALID-PARAMS)
    
    ;; Create access request
    (map-set research-requests request-id
      {
        researcher: tx-sender,
        data-id: data-id,
        request-purpose: request-purpose,
        access-duration: access-duration,
        payment-amount: access-fee,
        status: ACCESS-REQUESTED,
        requested-at: stacks-block-height,
        approved-at: u0,
        expires-at: u0,
        ethics-approval-hash: ethics-approval-hash
      }
    )
    
    ;; Update institution stats
    (map-set research-institutions tx-sender
      (merge institution {
        total-access-requests: (+ (get total-access-requests institution) u1)
      })
    )
    
    (var-set next-research-id (+ request-id u1))
    (ok request-id)
  )
)

;; Approve research access (called by contract owner or data contributor)
(define-public (approve-research-access (request-id uint))
  (let
    (
      (request (unwrap! (map-get? research-requests request-id) ERR-NOT-FOUND))
      (dataset (unwrap! (map-get? bci-datasets (get data-id request)) ERR-NOT-FOUND))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) 
                  (is-eq tx-sender (get contributor dataset))) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status request) ACCESS-REQUESTED) ERR-INVALID-PARAMS)
    
    ;; Update request status
    (map-set research-requests request-id
      (merge request {
        status: ACCESS-APPROVED,
        approved-at: stacks-block-height,
        expires-at: (+ stacks-block-height (* (get access-duration request) u144)) ;; ~24h per day
      })
    )
    
    ;; Set up consent tracking
    (map-set data-consent {data-id: (get data-id request), researcher: (get researcher request)}
      {
        consent-given: true,
        consent-timestamp: stacks-block-height,
        consent-duration: (get access-duration request),
        specific-permissions: u255, ;; Full permissions for now
        withdrawal-notice: u7 ;; 7 days notice
      }
    )
    
    ;; Update institution stats
    (let
      (
        (institution (unwrap! (map-get? research-institutions (get researcher request)) ERR-NOT-FOUND))
      )
      (map-set research-institutions (get researcher request)
        (merge institution {
          approved-requests: (+ (get approved-requests institution) u1),
          current-subscriptions: (+ (get current-subscriptions institution) u1)
        })
      )
    )
    
    (ok true)
  )
)

;; Log data access for transparency
(define-public (log-data-access (data-id uint) (access-type (string-ascii 32)) 
                               (data-subset (string-ascii 64)) (computation-hash (buff 32)))
  (let
    (
      (dataset (unwrap! (map-get? bci-datasets data-id) ERR-NOT-FOUND))
      (consent (map-get? data-consent {data-id: data-id, researcher: tx-sender}))
    )
    (asserts! (is-some consent) ERR-UNAUTHORIZED)
    (asserts! (get consent-given (unwrap! consent ERR-UNAUTHORIZED)) ERR-UNAUTHORIZED)
    
    ;; Log the access
    (map-set access-logs {data-id: data-id, researcher: tx-sender, timestamp: stacks-block-height}
      {
        access-type: access-type,
        data-subset: data-subset,
        computation-hash: computation-hash,
        result-published: false
      }
    )
    
    ;; Update dataset access count
    (map-set bci-datasets data-id
      (merge dataset {
        access-count: (+ (get access-count dataset) u1)
      })
    )
    
    (ok true)
  )
)

;; Report research outcome to share benefits
(define-public (report-research-outcome (data-ids (list 20 uint)) (publication-hash (buff 32)) 
                                       (patent-filed bool) (commercial-value uint) (outcome-type (string-ascii 32)))
  (let
    (
      (outcome-id (var-get next-research-id)) ;; Reuse counter
      (institution (unwrap! (map-get? research-institutions tx-sender) ERR-INVALID-RESEARCHER))
      (contributor-rewards (/ commercial-value u2)) ;; 50% to contributors
    )
    (asserts! (> (len data-ids) u0) ERR-INVALID-PARAMS)
    (asserts! (> commercial-value u0) ERR-INVALID-PARAMS)
    
    ;; Calculate and distribute rewards to contributors
    (let
      (
        (reward-per-contributor (/ contributor-rewards (len data-ids)))
        (contributors (get-data-contributors data-ids))
      )
      ;; Store research outcome
      (map-set research-outcomes outcome-id
        {
          researcher: tx-sender,
          data-contributors: contributors,
          publication-hash: publication-hash,
          patent-filed: patent-filed,
          commercial-value: commercial-value,
          contributor-rewards: contributor-rewards,
          outcome-type: outcome-type,
          impact-score: u1000 ;; Base impact score
        }
      )
      
      ;; Distribute rewards (simplified - would need iteration in real implementation)
      (unwrap! (distribute-outcome-rewards contributors reward-per-contributor) ERR-INVALID-PARAMS)
      (ok outcome-id)
    )
  )
)

;; Withdraw consent for data usage
(define-public (withdraw-consent (data-id uint))
  (let
    (
      (dataset (unwrap! (map-get? bci-datasets data-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get contributor dataset)) ERR-UNAUTHORIZED)
    
    ;; Update consent status
    (map-set bci-datasets data-id
      (merge dataset {
        consent-status: CONSENT-REVOKED,
        consent-expiry: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Withdraw earnings
(define-public (withdraw-earnings (amount uint))
  (let
    (
      (current-balance (default-to u0 (map-get? contributor-balances tx-sender)))
    )
    (asserts! (<= amount current-balance) ERR-INSUFFICIENT-BALANCE)
    (asserts! (> amount u0) ERR-INVALID-PARAMS)
    
    ;; Update balance
    (map-set contributor-balances tx-sender (- current-balance amount))
    
    ;; In real implementation, would transfer STX tokens
    (ok amount)
  )
)

;; Read-only functions

;; Get dataset information
(define-read-only (get-dataset (data-id uint))
  (map-get? bci-datasets data-id)
)

;; Get contributor profile
(define-read-only (get-contributor (contributor principal))
  (map-get? data-contributors contributor)
)

;; Get research institution
(define-read-only (get-research-institution (institution principal))
  (map-get? research-institutions institution)
)

;; Get research request
(define-read-only (get-research-request (request-id uint))
  (map-get? research-requests request-id)
)

;; Get contributor balance
(define-read-only (get-contributor-balance (contributor principal))
  (default-to u0 (map-get? contributor-balances contributor))
)

;; Get consent status
(define-read-only (get-consent-status (data-id uint) (researcher principal))
  (map-get? data-consent {data-id: data-id, researcher: researcher})
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-contributors: (var-get total-contributors),
    total-researchers: (var-get total-researchers),
    total-datasets: (var-get total-datasets),
    platform-fee-rate: (var-get platform-fee-rate),
    base-data-reward: (var-get base-data-reward)
  }
)

;; Helper functions

;; Get contributors for a list of data IDs (simplified)
(define-private (get-data-contributors (data-ids (list 20 uint)))
  (list tx-sender) ;; Simplified implementation
)

;; Distribute outcome rewards (simplified)
(define-private (distribute-outcome-rewards (contributors (list 20 principal)) (reward-amount uint))
  (begin
    ;; In real implementation, would iterate through contributors
    ;; and distribute rewards proportionally
    (ok true)
  )
)

;; title: neural-vault
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

