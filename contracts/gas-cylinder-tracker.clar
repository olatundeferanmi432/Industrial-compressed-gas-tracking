;; title: gas-cylinder-tracker
;; version: 1.0.0
;; summary: Safety management platform for tracking gas cylinders, inspections, and compliance
;; description: Manages cylinder inventory, inspection schedules, handling compliance, storage monitoring, and refill coordination

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-invalid-value (err u105))
(define-constant err-inspection-expired (err u106))
(define-constant err-unsafe (err u107))
(define-constant err-already-assigned (err u108))

;; Data Variables
(define-data-var total-cylinders uint u0)
(define-data-var total-inspections uint u0)
(define-data-var total-refills uint u0)
(define-data-var total-incidents uint u0)
(define-data-var administrator principal contract-owner)

;; Data Maps

;; Cylinder inventory
(define-map cylinders
  { cylinder-id: uint }
  {
    serial-number: (string-ascii 50),
    gas-type: (string-ascii 50),
    capacity: uint,
    owner: principal,
    location: (string-ascii 100),
    status: (string-ascii 20),
    last-inspection: uint,
    next-inspection-due: uint,
    pressure-rating: uint,
    manufacturing-date: uint,
    registered-at: uint
  }
)

;; Inspection records
(define-map inspections
  { inspection-id: uint }
  {
    cylinder-id: uint,
    inspector: principal,
    inspection-date: uint,
    inspection-type: (string-ascii 50),
    result: (string-ascii 20),
    notes: (string-ascii 200),
    next-inspection-date: uint,
    certified: bool
  }
)

;; Storage locations and conditions
(define-map storage-records
  { storage-id: uint }
  {
    cylinder-id: uint,
    facility-location: (string-ascii 100),
    storage-type: (string-ascii 50),
    temperature-controlled: bool,
    ventilation-adequate: bool,
    segregation-compliant: bool,
    recorded-at: uint,
    recorded-by: principal
  }
)

;; Refill requests and completions
(define-map refills
  { refill-id: uint }
  {
    cylinder-id: uint,
    requested-by: principal,
    request-date: uint,
    supplier: (optional principal),
    status: (string-ascii 20),
    scheduled-date: (optional uint),
    completed-date: (optional uint),
    gas-type: (string-ascii 50),
    quantity: uint
  }
)

;; Handling compliance records
(define-map compliance-records
  { compliance-id: uint }
  {
    cylinder-id: uint,
    handler: principal,
    activity-type: (string-ascii 50),
    compliant: bool,
    timestamp: uint,
    notes: (optional (string-ascii 200))
  }
)

;; Incident reports
(define-map incidents
  { incident-id: uint }
  {
    cylinder-id: uint,
    reported-by: principal,
    incident-type: (string-ascii 50),
    severity: (string-ascii 20),
    description: (string-ascii 200),
    reported-at: uint,
    resolved: bool,
    resolution-notes: (optional (string-ascii 200))
  }
)

;; Authorized safety inspectors
(define-map authorized-inspectors
  { inspector: principal }
  { authorized: bool, certification: (string-ascii 50) }
)

;; Authorized gas suppliers
(define-map authorized-suppliers
  { supplier: principal }
  { authorized: bool, company-name: (string-ascii 100) }
)

;; Authorized facility managers
(define-map authorized-managers
  { manager: principal }
  { authorized: bool, facility: (string-ascii 100) }
)

(define-data-var cylinder-nonce uint u0)
(define-data-var inspection-nonce uint u0)
(define-data-var storage-nonce uint u0)
(define-data-var refill-nonce uint u0)
(define-data-var compliance-nonce uint u0)
(define-data-var incident-nonce uint u0)

;; Public Functions

;; Register new cylinder
(define-public (register-cylinder (serial-number (string-ascii 50)) (gas-type (string-ascii 50)) (capacity uint) (location (string-ascii 100)) (pressure-rating uint) (manufacturing-date uint))
  (let
    (
      (cylinder-id (var-get cylinder-nonce))
    )
    (asserts! (is-authorized-manager tx-sender) err-unauthorized)
    (asserts! (> capacity u0) err-invalid-value)
    
    (map-set cylinders
      { cylinder-id: cylinder-id }
      {
        serial-number: serial-number,
        gas-type: gas-type,
        capacity: capacity,
        owner: tx-sender,
        location: location,
        status: "registered",
        last-inspection: u0,
        next-inspection-due: (+ block-height u52560),
        pressure-rating: pressure-rating,
        manufacturing-date: manufacturing-date,
        registered-at: block-height
      }
    )
    
    (var-set cylinder-nonce (+ cylinder-id u1))
    (var-set total-cylinders (+ (var-get total-cylinders) u1))
    (ok cylinder-id)
  )
)

;; Record inspection
(define-public (record-inspection (cylinder-id uint) (inspection-type (string-ascii 50)) (result (string-ascii 20)) (notes (string-ascii 200)) (inspection-interval uint))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
      (inspection-id (var-get inspection-nonce))
      (next-due (+ block-height inspection-interval))
    )
    (asserts! (is-authorized-inspector tx-sender) err-unauthorized)
    
    (map-set inspections
      { inspection-id: inspection-id }
      {
        cylinder-id: cylinder-id,
        inspector: tx-sender,
        inspection-date: block-height,
        inspection-type: inspection-type,
        result: result,
        notes: notes,
        next-inspection-date: next-due,
        certified: (is-eq result "passed")
      }
    )
    
    ;; Update cylinder inspection dates and status
    (map-set cylinders
      { cylinder-id: cylinder-id }
      (merge cylinder {
        last-inspection: block-height,
        next-inspection-due: next-due,
        status: (if (is-eq result "passed") "operational" "needs-maintenance")
      })
    )
    
    (var-set inspection-nonce (+ inspection-id u1))
    (var-set total-inspections (+ (var-get total-inspections) u1))
    (ok inspection-id)
  )
)

;; Record storage conditions
(define-public (record-storage-conditions (cylinder-id uint) (facility-location (string-ascii 100)) (storage-type (string-ascii 50)) (temperature-controlled bool) (ventilation-adequate bool) (segregation-compliant bool))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
      (storage-id (var-get storage-nonce))
    )
    (asserts! (is-authorized-manager tx-sender) err-unauthorized)
    
    (map-set storage-records
      { storage-id: storage-id }
      {
        cylinder-id: cylinder-id,
        facility-location: facility-location,
        storage-type: storage-type,
        temperature-controlled: temperature-controlled,
        ventilation-adequate: ventilation-adequate,
        segregation-compliant: segregation-compliant,
        recorded-at: block-height,
        recorded-by: tx-sender
      }
    )
    
    (var-set storage-nonce (+ storage-id u1))
    (ok storage-id)
  )
)

;; Request refill
(define-public (request-refill (cylinder-id uint) (gas-type (string-ascii 50)) (quantity uint))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
      (refill-id (var-get refill-nonce))
    )
    (asserts! (or (is-eq tx-sender (get owner cylinder)) (is-authorized-manager tx-sender)) err-unauthorized)
    (asserts! (> (get next-inspection-due cylinder) block-height) err-inspection-expired)
    (asserts! (is-eq (get status cylinder) "operational") err-unsafe)
    
    (map-set refills
      { refill-id: refill-id }
      {
        cylinder-id: cylinder-id,
        requested-by: tx-sender,
        request-date: block-height,
        supplier: none,
        status: "pending",
        scheduled-date: none,
        completed-date: none,
        gas-type: gas-type,
        quantity: quantity
      }
    )
    
    (var-set refill-nonce (+ refill-id u1))
    (ok refill-id)
  )
)

;; Schedule refill (by supplier)
(define-public (schedule-refill (refill-id uint) (scheduled-date uint))
  (let
    (
      (refill (unwrap! (map-get? refills { refill-id: refill-id }) err-not-found))
    )
    (asserts! (is-authorized-supplier tx-sender) err-unauthorized)
    (asserts! (is-eq (get status refill) "pending") err-invalid-status)
    
    (map-set refills
      { refill-id: refill-id }
      (merge refill {
        supplier: (some tx-sender),
        status: "scheduled",
        scheduled-date: (some scheduled-date)
      })
    )
    
    (ok true)
  )
)

;; Complete refill
(define-public (complete-refill (refill-id uint))
  (let
    (
      (refill (unwrap! (map-get? refills { refill-id: refill-id }) err-not-found))
    )
    (asserts! (is-authorized-supplier tx-sender) err-unauthorized)
    (asserts! (is-eq (some tx-sender) (get supplier refill)) err-unauthorized)
    (asserts! (is-eq (get status refill) "scheduled") err-invalid-status)
    
    (map-set refills
      { refill-id: refill-id }
      (merge refill {
        status: "completed",
        completed-date: (some block-height)
      })
    )
    
    (var-set total-refills (+ (var-get total-refills) u1))
    (ok true)
  )
)

;; Record handling compliance
(define-public (record-compliance (cylinder-id uint) (activity-type (string-ascii 50)) (compliant bool) (notes (string-ascii 200)))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
      (compliance-id (var-get compliance-nonce))
    )
    
    (map-set compliance-records
      { compliance-id: compliance-id }
      {
        cylinder-id: cylinder-id,
        handler: tx-sender,
        activity-type: activity-type,
        compliant: compliant,
        timestamp: block-height,
        notes: (some notes)
      }
    )
    
    (var-set compliance-nonce (+ compliance-id u1))
    (ok compliance-id)
  )
)

;; Report incident
(define-public (report-incident (cylinder-id uint) (incident-type (string-ascii 50)) (severity (string-ascii 20)) (description (string-ascii 200)))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
      (incident-id (var-get incident-nonce))
    )
    
    (map-set incidents
      { incident-id: incident-id }
      {
        cylinder-id: cylinder-id,
        reported-by: tx-sender,
        incident-type: incident-type,
        severity: severity,
        description: description,
        reported-at: block-height,
        resolved: false,
        resolution-notes: none
      }
    )
    
    ;; Mark cylinder as requiring attention
    (map-set cylinders
      { cylinder-id: cylinder-id }
      (merge cylinder { status: "incident-reported" })
    )
    
    (var-set incident-nonce (+ incident-id u1))
    (var-set total-incidents (+ (var-get total-incidents) u1))
    (ok incident-id)
  )
)

;; Resolve incident
(define-public (resolve-incident (incident-id uint) (resolution-notes (string-ascii 200)))
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id }) err-not-found))
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: (get cylinder-id incident) }) err-not-found))
    )
    (asserts! (is-authorized-manager tx-sender) err-unauthorized)
    (asserts! (not (get resolved incident)) err-invalid-status)
    
    (map-set incidents
      { incident-id: incident-id }
      (merge incident {
        resolved: true,
        resolution-notes: (some resolution-notes)
      })
    )
    
    ;; Update cylinder status
    (map-set cylinders
      { cylinder-id: (get cylinder-id incident) }
      (merge cylinder { status: "needs-inspection" })
    )
    
    (ok true)
  )
)

;; Update cylinder location
(define-public (update-cylinder-location (cylinder-id uint) (new-location (string-ascii 100)))
  (let
    (
      (cylinder (unwrap! (map-get? cylinders { cylinder-id: cylinder-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get owner cylinder)) (is-authorized-manager tx-sender)) err-unauthorized)
    
    (map-set cylinders
      { cylinder-id: cylinder-id }
      (merge cylinder { location: new-location })
    )
    
    (ok true)
  )
)

;; Authorize inspector
(define-public (authorize-inspector (inspector principal) (certification (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender (var-get administrator)) err-owner-only)
    (ok (map-set authorized-inspectors
      { inspector: inspector }
      { authorized: true, certification: certification }
    ))
  )
)

;; Authorize supplier
(define-public (authorize-supplier (supplier principal) (company-name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender (var-get administrator)) err-owner-only)
    (ok (map-set authorized-suppliers
      { supplier: supplier }
      { authorized: true, company-name: company-name }
    ))
  )
)

;; Authorize facility manager
(define-public (authorize-manager (manager principal) (facility (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender (var-get administrator)) err-owner-only)
    (ok (map-set authorized-managers
      { manager: manager }
      { authorized: true, facility: facility }
    ))
  )
)

;; Read-only Functions

;; Get cylinder details
(define-read-only (get-cylinder (cylinder-id uint))
  (map-get? cylinders { cylinder-id: cylinder-id })
)

;; Get inspection details
(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections { inspection-id: inspection-id })
)

;; Get storage record
(define-read-only (get-storage-record (storage-id uint))
  (map-get? storage-records { storage-id: storage-id })
)

;; Get refill details
(define-read-only (get-refill (refill-id uint))
  (map-get? refills { refill-id: refill-id })
)

;; Get compliance record
(define-read-only (get-compliance-record (compliance-id uint))
  (map-get? compliance-records { compliance-id: compliance-id })
)

;; Get incident details
(define-read-only (get-incident (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

;; Get total cylinders
(define-read-only (get-total-cylinders)
  (ok (var-get total-cylinders))
)

;; Get total inspections
(define-read-only (get-total-inspections)
  (ok (var-get total-inspections))
)

;; Get total refills
(define-read-only (get-total-refills)
  (ok (var-get total-refills))
)

;; Get total incidents
(define-read-only (get-total-incidents)
  (ok (var-get total-incidents))
)

;; Check if cylinder inspection is current
(define-read-only (is-inspection-current (cylinder-id uint))
  (match (map-get? cylinders { cylinder-id: cylinder-id })
    cylinder (ok (> (get next-inspection-due cylinder) block-height))
    (ok false)
  )
)

;; Private Functions

;; Check if caller is authorized inspector
(define-private (is-authorized-inspector (inspector principal))
  (default-to false (get authorized (map-get? authorized-inspectors { inspector: inspector })))
)

;; Check if caller is authorized supplier
(define-private (is-authorized-supplier (supplier principal))
  (default-to false (get authorized (map-get? authorized-suppliers { supplier: supplier })))
)

;; Check if caller is authorized manager
(define-private (is-authorized-manager (manager principal))
  (default-to false (get authorized (map-get? authorized-managers { manager: manager })))
)

