;; FanDAO - Blockchain Fanfiction DAO Smart Contract
;; A decentralized platform for collaborative fanfiction storytelling

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-VOTED (err u103))
(define-constant ERR-STORY-NOT-ACTIVE (err u104))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u105))
(define-constant ERR-PROPOSAL-CLOSED (err u106))
(define-constant ERR-ALREADY-EXISTS (err u107))

;; Story Status Constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-COMPLETED u2)
(define-constant STATUS-ARCHIVED u3)
(define-constant STATUS-PAUSED u4)

;; Proposal Status Constants
(define-constant PROPOSAL-ACTIVE u1)
(define-constant PROPOSAL-PASSED u2)
(define-constant PROPOSAL-FAILED u3)
(define-constant PROPOSAL-EXECUTED u4)

;; Minimum reputation required for certain actions
(define-constant MIN-REPUTATION-TO-CREATE u10)
(define-constant MIN-REPUTATION-TO-PROPOSE u50)

;; Data Variables
(define-data-var next-story-id uint u1)
(define-data-var next-chapter-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var total-stories uint u0)
(define-data-var platform-fee uint u0)

;; Data Maps

;; Story Data Structure
(define-map stories
  { story-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    genre: (string-ascii 50),
    author: principal,
    status: uint,
    chapter-count: uint,
    total-votes: uint,
    created-at: uint,
    updated-at: uint
  }
)

;; Chapter Data Structure
(define-map chapters
  { chapter-id: uint }
  {
    story-id: uint,
    content-hash: (string-ascii 64),
    preview: (string-ascii 200),
    author: principal,
    upvotes: uint,
    downvotes: uint,
    created-at: uint,
    is-approved: bool
  }
)

;; Author Statistics
(define-map authors
  { author: principal }
  {
    reputation: uint,
    stories-created: uint,
    chapters-submitted: uint,
    total-votes-received: uint,
    joined-at: uint
  }
)

;; Voting Records
(define-map chapter-votes
  { voter: principal, chapter-id: uint }
  { vote-type: bool, voted-at: uint }
)

(define-map story-votes
  { voter: principal, story-id: uint }
  { vote-type: bool, voted-at: uint }
)

;; Governance Proposals
(define-map proposals
  { proposal-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposer: principal,
    yes-votes: uint,
    no-votes: uint,
    status: uint,
    created-at: uint,
    voting-ends-at: uint,
    execution-data: (optional (string-ascii 200))
  }
)

(define-map proposal-votes
  { voter: principal, proposal-id: uint }
  { vote-type: bool, voted-at: uint }
)

;; Story to Chapter Mapping
(define-map story-chapters
  { story-id: uint, chapter-index: uint }
  { chapter-id: uint }
)

;; Featured Stories
(define-map featured-stories
  { story-id: uint }
  { featured-at: uint, featured-by: principal }
)

;; STORY MANAGEMENT FUNCTIONS

;; Create a new story
(define-public (create-story (title (string-ascii 100)) (description (string-ascii 500)) (genre (string-ascii 50)))
  (let
    (
      (story-id (var-get next-story-id))
      (current-block stacks-block-height)
      (author tx-sender)
    )
    ;; Check minimum reputation requirement
    (asserts! (>= (get-author-reputation author) MIN-REPUTATION-TO-CREATE) ERR-INSUFFICIENT-REPUTATION)
    
    ;; Validate inputs
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (> (len genre) u0) ERR-INVALID-INPUT)
    
    ;; Create story record
    (map-set stories
      { story-id: story-id }
      {
        title: title,
        description: description,
        genre: genre,
        author: author,
        status: STATUS-ACTIVE,
        chapter-count: u0,
        total-votes: u0,
        created-at: current-block,
        updated-at: current-block
      }
    )
    
    ;; Update author stats
    (update-author-stats author u0 u1 u0 u0)
    
    ;; Increment counters
    (var-set next-story-id (+ story-id u1))
    (var-set total-stories (+ (var-get total-stories) u1))
    
    (ok story-id)
  )
)

;; Get story details
(define-read-only (get-story (story-id uint))
  (map-get? stories { story-id: story-id })
)

;; Update story status (only by author or contract owner)
(define-public (update-story-status (story-id uint) (new-status uint))
  (let
    (
      (story (unwrap! (map-get? stories { story-id: story-id }) ERR-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Check authorization
    (asserts! (or (is-eq caller (get author story)) (is-eq caller CONTRACT-OWNER)) ERR-UNAUTHORIZED)
    
    ;; Validate status
    (asserts! (and (>= new-status u1) (<= new-status u4)) ERR-INVALID-INPUT)
    
    ;; Update story
    (map-set stories
      { story-id: story-id }
      (merge story { status: new-status, updated-at: stacks-block-height })
    )
    
    (ok true)
  )
)

;; CHAPTER MANAGEMENT FUNCTIONS

;; Submit a new chapter
(define-public (submit-chapter (story-id uint) (content-hash (string-ascii 64)) (preview (string-ascii 200)))
  (let
    (
      (chapter-id (var-get next-chapter-id))
      (story (unwrap! (map-get? stories { story-id: story-id }) ERR-NOT-FOUND))
      (author tx-sender)
      (current-block stacks-block-height)
    )
    ;; Check if story is active
    (asserts! (is-eq (get status story) STATUS-ACTIVE) ERR-STORY-NOT-ACTIVE)
    
    ;; Validate inputs
    (asserts! (> (len content-hash) u0) ERR-INVALID-INPUT)
    (asserts! (> (len preview) u0) ERR-INVALID-INPUT)
    
    ;; Create chapter record
    (map-set chapters
      { chapter-id: chapter-id }
      {
        story-id: story-id,
        content-hash: content-hash,
        preview: preview,
        author: author,
        upvotes: u0,
        downvotes: u0,
        created-at: current-block,
        is-approved: false
      }
    )
    
    ;; Map chapter to story
    (map-set story-chapters
      { story-id: story-id, chapter-index: (get chapter-count story) }
      { chapter-id: chapter-id }
    )
    
    ;; Update story chapter count
    (map-set stories
      { story-id: story-id }
      (merge story {
        chapter-count: (+ (get chapter-count story) u1),
        updated-at: current-block
      })
    )
    
    ;; Update author stats
    (update-author-stats author u0 u0 u1 u0)
    
    ;; Increment chapter counter
    (var-set next-chapter-id (+ chapter-id u1))
    
    (ok chapter-id)
  )
)

;; Get chapter details
(define-read-only (get-chapter (chapter-id uint))
  (map-get? chapters { chapter-id: chapter-id })
)

;; Vote on a chapter
(define-public (vote-on-chapter (chapter-id uint) (vote-type bool))
  (let
    (
      (chapter (unwrap! (map-get? chapters { chapter-id: chapter-id }) ERR-NOT-FOUND))
      (voter tx-sender)
      (current-block stacks-block-height)
      (existing-vote (map-get? chapter-votes { voter: voter, chapter-id: chapter-id }))
    )
    ;; Check if already voted
    (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
    
    ;; Record vote
    (map-set chapter-votes
      { voter: voter, chapter-id: chapter-id }
      { vote-type: vote-type, voted-at: current-block }
    )
    
    ;; Update chapter vote counts
    (if vote-type
      (map-set chapters
        { chapter-id: chapter-id }
        (merge chapter { upvotes: (+ (get upvotes chapter) u1) })
      )
      (map-set chapters
        { chapter-id: chapter-id }
        (merge chapter { downvotes: (+ (get downvotes chapter) u1) })
      )
    )
    
    ;; Update chapter author reputation
    (update-author-stats (get author chapter) u0 u0 u0 u1)
    
    (ok true)
  )
)

;; AUTHOR MANAGEMENT FUNCTIONS

;; Get author information
(define-read-only (get-author-info (author principal))
  (map-get? authors { author: author })
)

;; Get author reputation
(define-read-only (get-author-reputation (author principal))
  (match (map-get? authors { author: author })
    author-info (get reputation author-info)
    u0
  )
)

;; Update author statistics (internal function)
(define-private (update-author-stats (author principal) (reputation-change uint) (stories-change uint) (chapters-change uint) (votes-change uint))
  (let
    (
      (current-stats (default-to
        {
          reputation: u0,
          stories-created: u0,
          chapters-submitted: u0,
          total-votes-received: u0,
          joined-at: stacks-block-height
        }
        (map-get? authors { author: author })
      ))
    )
    (map-set authors
      { author: author }
      {
        reputation: (+ (get reputation current-stats) reputation-change),
        stories-created: (+ (get stories-created current-stats) stories-change),
        chapters-submitted: (+ (get chapters-submitted current-stats) chapters-change),
        total-votes-received: (+ (get total-votes-received current-stats) votes-change),
        joined-at: (get joined-at current-stats)
      }
    )
  )
)

;; Award reputation to author (only contract owner)
(define-public (award-reputation (author principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (update-author-stats author amount u0 u0 u0)
    (ok true)
  )
)

;; GOVERNANCE FUNCTIONS

;; Create a governance proposal
(define-public (create-proposal (title (string-ascii 100)) (description (string-ascii 500)) (execution-data (optional (string-ascii 200))))
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (proposer tx-sender)
      (current-block stacks-block-height)
      (voting-period u1000) ;; ~7 days in blocks
    )
    ;; Check minimum reputation
    (asserts! (>= (get-author-reputation proposer) MIN-REPUTATION-TO-PROPOSE) ERR-INSUFFICIENT-REPUTATION)
    
    ;; Validate inputs
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    
    ;; Create proposal
    (map-set proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        proposer: proposer,
        yes-votes: u0,
        no-votes: u0,
        status: PROPOSAL-ACTIVE,
        created-at: current-block,
        voting-ends-at: (+ current-block voting-period),
        execution-data: execution-data
      }
    )
    
    ;; Increment proposal counter
    (var-set next-proposal-id (+ proposal-id u1))
    
    (ok proposal-id)
  )
)

;; Vote on a governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-type bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (voter tx-sender)
      (current-block stacks-block-height)
      (existing-vote (map-get? proposal-votes { voter: voter, proposal-id: proposal-id }))
    )
    ;; Check if proposal is active and within voting period
    (asserts! (is-eq (get status proposal) PROPOSAL-ACTIVE) ERR-PROPOSAL-CLOSED)
    (asserts! (<= current-block (get voting-ends-at proposal)) ERR-PROPOSAL-CLOSED)
    
    ;; Check if already voted
    (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
    
    ;; Record vote
    (map-set proposal-votes
      { voter: voter, proposal-id: proposal-id }
      { vote-type: vote-type, voted-at: current-block }
    )
    
    ;; Update proposal vote counts
    (if vote-type
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { yes-votes: (+ (get yes-votes proposal) u1) })
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { no-votes: (+ (get no-votes proposal) u1) })
      )
    )
    
    (ok true)
  )
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Execute approved proposal (only contract owner)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    ;; Only contract owner can execute
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    
    ;; Check if proposal passed (simple majority)
    (asserts! (> (get yes-votes proposal) (get no-votes proposal)) ERR-PROPOSAL-CLOSED)
    (asserts! (is-eq (get status proposal) PROPOSAL-ACTIVE) ERR-PROPOSAL-CLOSED)
    
    ;; Mark as executed
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: PROPOSAL-EXECUTED })
    )
    
    (ok true)
  )
)

;; UTILITY FUNCTIONS

;; Get total story count
(define-read-only (get-story-count)
  (var-get total-stories)
)

;; Get next story ID
(define-read-only (get-next-story-id)
  (var-get next-story-id)
)

;; Get chapter votes
(define-read-only (get-chapter-votes (chapter-id uint))
  (match (map-get? chapters { chapter-id: chapter-id })
    chapter {
      upvotes: (get upvotes chapter),
      downvotes: (get downvotes chapter)
    }
    { upvotes: u0, downvotes: u0 }
  )
)

;; Check if user voted on chapter
(define-read-only (has-voted-on-chapter (voter principal) (chapter-id uint))
  (is-some (map-get? chapter-votes { voter: voter, chapter-id: chapter-id }))
)

;; Check if user voted on proposal
(define-read-only (has-voted-on-proposal (voter principal) (proposal-id uint))
  (is-some (map-get? proposal-votes { voter: voter, proposal-id: proposal-id }))
)

;; Get stories by author
(define-read-only (get-author-story-count (author principal))
  (match (map-get? authors { author: author })
    author-info (get stories-created author-info)
    u0
  )
)

;; Feature a story (only contract owner)
(define-public (feature-story (story-id uint))
  (let
    (
      (story (unwrap! (map-get? stories { story-id: story-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    
    (map-set featured-stories
      { story-id: story-id }
      { featured-at: stacks-block-height, featured-by: tx-sender }
    )
    
    (ok true)
  )
)

;; Check if story is featured
(define-read-only (is-story-featured (story-id uint))
  (is-some (map-get? featured-stories { story-id: story-id }))
)

;; Set platform fee (only contract owner)
(define-public (set-platform-fee (fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set platform-fee fee)
    (ok true)
  )
)

;; Get platform fee
(define-read-only (get-platform-fee)
  (var-get platform-fee)
)

;; Initialize author if not exists (called automatically)
(define-private (ensure-author-exists (author principal))
  (match (map-get? authors { author: author })
    existing-author true
    (map-set authors
      { author: author }
      {
        reputation: u10, ;; Starting reputation
        stories-created: u0,
        chapters-submitted: u0,
        total-votes-received: u0,
        joined-at: stacks-block-height
      }
    )
  )
)

;; title: fanfiction-dao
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

