;; Vessel Registrar Smart Contract
;; Manages boat registration with safety inspection tracking and fee collection

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-inspection-required (err u105))
(define-constant err-expired (err u106))

;; Data Variables
(define-data-var vessel-id-nonce uint u0)
(define-data-var inspection-id-nonce uint u0)
(define-data-var transfer-id-nonce uint u0)

;; Status constants
(define-constant status-active "active")
(define-constant status-expired "expired")
(define-constant status-suspended "suspended")
(define-constant status-revoked "revoked")

;; Data Maps

;; Vessel registry
(define-map vessels
  { vessel-id: uint }
  {
    hull-identification-number: (string-ascii 64),
    vessel-type: (string-utf8 100),
    length-feet: uint,
    year-built: uint,
    owner: principal,
    registration-date: uint,
    expiry-date: uint,
    last-inspection-date: uint,
    status: (string-ascii 20),
    registration-fee: uint
  }
)

;; Hull ID to vessel ID mapping
(define-map hull-to-vessel
  { hull-identification-number: (string-ascii 64) }
  { vessel-id: uint }
)

;; Safety inspections
(define-map inspections
  { inspection-id: uint }
  {
    vessel-id: uint,
    inspection-date: uint,
    inspector: principal,
    passed: bool,
    notes: (string-utf8 256)
  }
)

;; Transfer records
(define-map transfers
  { transfer-id: uint }
  {
    vessel-id: uint,
    from-owner: principal,
    to-owner: principal,
    transfer-date: uint,
    transfer-fee: uint
  }
)

;; Fee payments
(define-map fee-payments
  { vessel-id: uint, payment-date: uint }
  {
    amount: uint,
    payment-type: (string-ascii 20),
    paid-by: principal
  }
)

;; Vessel inspection count
(define-map vessel-inspection-count
  { vessel-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-vessel (vessel-id uint))
  (map-get? vessels { vessel-id: vessel-id })
)

(define-read-only (get-vessel-by-hull (hull-identification-number (string-ascii 64)))
  (match (map-get? hull-to-vessel { hull-identification-number: hull-identification-number })
    entry (map-get? vessels { vessel-id: (get vessel-id entry) })
    none
  )
)

(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections { inspection-id: inspection-id })
)

(define-read-only (get-transfer (transfer-id uint))
  (map-get? transfers { transfer-id: transfer-id })
)

(define-read-only (get-inspection-count (vessel-id uint))
  (default-to u0
    (get count (map-get? vessel-inspection-count { vessel-id: vessel-id }))
  )
)

(define-read-only (is-vessel-active (vessel-id uint))
  (match (map-get? vessels { vessel-id: vessel-id })
    vessel (and
      (is-eq (get status vessel) status-active)
      (>= (get expiry-date vessel) stacks-block-height)
    )
    false
  )
)

(define-read-only (get-vessel-nonce)
  (var-get vessel-id-nonce)
)

;; Public functions

;; Register new vessel
(define-public (register-vessel
    (hull-identification-number (string-ascii 64))
    (vessel-type (string-utf8 100))
    (length-feet uint)
    (year-built uint)
    (registration-fee uint)
  )
  (let
    (
      (new-id (+ (var-get vessel-id-nonce) u1))
      (expiry (+ stacks-block-height u52560)) ;; ~1 year
    )
    ;; Check hull ID doesn't exist
    (asserts! (is-none (map-get? hull-to-vessel { hull-identification-number: hull-identification-number })) err-already-exists)
    
    ;; Create vessel record
    (map-set vessels
      { vessel-id: new-id }
      {
        hull-identification-number: hull-identification-number,
        vessel-type: vessel-type,
        length-feet: length-feet,
        year-built: year-built,
        owner: tx-sender,
        registration-date: stacks-block-height,
        expiry-date: expiry,
        last-inspection-date: u0,
        status: status-active,
        registration-fee: registration-fee
      }
    )
    
    ;; Map hull ID to vessel ID
    (map-set hull-to-vessel
      { hull-identification-number: hull-identification-number }
      { vessel-id: new-id }
    )
    
    ;; Initialize inspection count
    (map-set vessel-inspection-count
      { vessel-id: new-id }
      { count: u0 }
    )
    
    ;; Increment nonce
    (var-set vessel-id-nonce new-id)
    
    (ok new-id)
  )
)

;; Record safety inspection
(define-public (record-inspection
    (vessel-id uint)
    (passed bool)
    (notes (string-utf8 256))
  )
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
      (new-inspection-id (+ (var-get inspection-id-nonce) u1))
      (current-count (get-inspection-count vessel-id))
    )
    ;; Record inspection
    (map-set inspections
      { inspection-id: new-inspection-id }
      {
        vessel-id: vessel-id,
        inspection-date: stacks-block-height,
        inspector: tx-sender,
        passed: passed,
        notes: notes
      }
    )
    
    ;; Update vessel inspection date
    (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel { last-inspection-date: stacks-block-height })
    )
    
    ;; Update inspection count
    (map-set vessel-inspection-count
      { vessel-id: vessel-id }
      { count: (+ current-count u1) }
    )
    
    ;; Increment inspection nonce
    (var-set inspection-id-nonce new-inspection-id)
    
    (ok new-inspection-id)
  )
)

;; Transfer vessel ownership
(define-public (transfer-vessel
    (vessel-id uint)
    (new-owner principal)
    (transfer-fee uint)
  )
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
      (new-transfer-id (+ (var-get transfer-id-nonce) u1))
    )
    ;; Verify caller is current owner
    (asserts! (is-eq (get owner vessel) tx-sender) err-unauthorized)
    
    ;; Verify vessel is active
    (asserts! (is-eq (get status vessel) status-active) err-invalid-status)
    
    ;; Update vessel owner
    (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel { owner: new-owner })
    )
    
    ;; Record transfer
    (map-set transfers
      { transfer-id: new-transfer-id }
      {
        vessel-id: vessel-id,
        from-owner: tx-sender,
        to-owner: new-owner,
        transfer-date: stacks-block-height,
        transfer-fee: transfer-fee
      }
    )
    
    ;; Increment transfer nonce
    (var-set transfer-id-nonce new-transfer-id)
    
    (ok new-transfer-id)
  )
)

;; Renew registration
(define-public (renew-registration (vessel-id uint) (renewal-fee uint))
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
      (new-expiry (+ (get expiry-date vessel) u52560))
    )
    ;; Verify caller is owner
    (asserts! (is-eq (get owner vessel) tx-sender) err-unauthorized)
    
    ;; Update expiry date
    (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel {
        expiry-date: new-expiry,
        status: status-active
      })
    )
    
    ;; Record fee payment
    (map-set fee-payments
      { vessel-id: vessel-id, payment-date: stacks-block-height }
      {
        amount: renewal-fee,
        payment-type: "renewal",
        paid-by: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Update vessel status (admin only)
(define-public (update-vessel-status (vessel-id uint) (new-status (string-ascii 20)))
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel { status: new-status })
    ))
  )
)

;; Suspend registration (admin only)
(define-public (suspend-registration (vessel-id uint))
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel { status: status-suspended })
    ))
  )
)

;; Revoke registration (admin only)
(define-public (revoke-registration (vessel-id uint))
  (let
    (
      (vessel (unwrap! (map-get? vessels { vessel-id: vessel-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set vessels
      { vessel-id: vessel-id }
      (merge vessel { status: status-revoked })
    ))
  )
)

;; title: vessel-registrar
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

