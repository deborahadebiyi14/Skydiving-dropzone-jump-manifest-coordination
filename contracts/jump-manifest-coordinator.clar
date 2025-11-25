;; title: jump-manifest-coordinator
;; version: 1.0.0
;; summary: Create jump manifests, calculate aircraft loads, coordinate jump runs, verify certifications, and ensure safety protocols
;; description: A comprehensive smart contract for dropzone operators to manage skydiving operations with complete safety compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-capacity-exceeded (err u103))
(define-constant err-weight-exceeded (err u104))
(define-constant err-certification-expired (err u105))
(define-constant err-manifest-closed (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-already-exists (err u108))

;; Jump types
(define-constant jump-type-tandem u1)
(define-constant jump-type-solo u2)
(define-constant jump-type-formation u3)
(define-constant jump-type-freefly u4)
(define-constant jump-type-wingsuit u5)

;; Manifest status
(define-constant status-open u1)
(define-constant status-boarding u2)
(define-constant status-airborne u3)
(define-constant status-completed u4)
(define-constant status-cancelled u5)

;; License levels
(define-constant license-student u1)
(define-constant license-a u2)
(define-constant license-b u3)
(define-constant license-c u4)
(define-constant license-d u5)

;; Data Variables
(define-data-var next-manifest-id uint u1)
(define-data-var next-jumper-id uint u1)
(define-data-var next-aircraft-id uint u1)

;; Data Maps

;; Aircraft registry
(define-map aircraft
  { aircraft-id: uint }
  {
    tail-number: (string-ascii 20),
    max-capacity: uint,
    max-weight-kg: uint,
    fuel-weight-kg: uint,
    is-active: bool,
    operator: principal
  }
)

;; Skydiver profiles
(define-map skydivers
  { jumper-id: uint }
  {
    name: (string-ascii 100),
    license-level: uint,
    license-number: (string-ascii 50),
    license-expiry: uint,
    medical-expiry: uint,
    reserve-repack-due: uint,
    total-jumps: uint,
    last-jump-date: uint,
    weight-kg: uint,
    emergency-contact: (string-ascii 100),
    is-active: bool
  }
)

;; Jump manifests
(define-map manifests
  { manifest-id: uint }
  {
    aircraft-id: uint,
    pilot: principal,
    manifest-master: principal,
    load-number: uint,
    planned-altitude-ft: uint,
    exit-altitude-ft: uint,
    total-weight-kg: uint,
    jumper-count: uint,
    status: uint,
    created-at: uint,
    takeoff-time: (optional uint),
    landing-time: (optional uint)
  }
)

;; Manifest slots - links jumpers to manifests
(define-map manifest-slots
  { manifest-id: uint, slot-number: uint }
  {
    jumper-id: uint,
    jump-type: uint,
    exit-order: uint,
    instructor-id: (optional uint),
    notes: (string-ascii 200)
  }
)

;; Weather conditions
(define-map weather-records
  { manifest-id: uint }
  {
    wind-speed-mph: uint,
    wind-direction-degrees: uint,
    temperature-celsius: int,
    cloud-ceiling-ft: uint,
    visibility-miles: uint,
    recorded-by: principal,
    recorded-at: uint
  }
)

;; Safety incidents
(define-map incidents
  { manifest-id: uint, incident-number: uint }
  {
    reporter: principal,
    incident-type: (string-ascii 50),
    description: (string-ascii 500),
    jumper-id: (optional uint),
    severity: uint,
    reported-at: uint
  }
)

;; Dropzone operators (authorized staff)
(define-map authorized-operators
  { operator: principal }
  { is-authorized: bool, role: (string-ascii 50) }
)

;; Public Functions

;; Register aircraft
(define-public (register-aircraft
    (tail-number (string-ascii 20))
    (max-capacity uint)
    (max-weight-kg uint)
    (fuel-weight-kg uint))
  (let
    (
      (aircraft-id (var-get next-aircraft-id))
    )
    (map-set aircraft
      { aircraft-id: aircraft-id }
      {
        tail-number: tail-number,
        max-capacity: max-capacity,
        max-weight-kg: max-weight-kg,
        fuel-weight-kg: fuel-weight-kg,
        is-active: true,
        operator: tx-sender
      }
    )
    (var-set next-aircraft-id (+ aircraft-id u1))
    (ok aircraft-id)
  )
)

;; Register skydiver
(define-public (register-skydiver
    (name (string-ascii 100))
    (license-level uint)
    (license-number (string-ascii 50))
    (license-expiry uint)
    (medical-expiry uint)
    (reserve-repack-due uint)
    (weight-kg uint)
    (emergency-contact (string-ascii 100)))
  (let
    (
      (jumper-id (var-get next-jumper-id))
    )
    (map-set skydivers
      { jumper-id: jumper-id }
      {
        name: name,
        license-level: license-level,
        license-number: license-number,
        license-expiry: license-expiry,
        medical-expiry: medical-expiry,
        reserve-repack-due: reserve-repack-due,
        total-jumps: u0,
        last-jump-date: u0,
        weight-kg: weight-kg,
        emergency-contact: emergency-contact,
        is-active: true
      }
    )
    (var-set next-jumper-id (+ jumper-id u1))
    (ok jumper-id)
  )
)

;; Create jump manifest
(define-public (create-manifest
    (aircraft-id uint)
    (pilot principal)
    (load-number uint)
    (planned-altitude-ft uint))
  (let
    (
      (manifest-id (var-get next-manifest-id))
      (plane (unwrap! (map-get? aircraft { aircraft-id: aircraft-id }) err-not-found))
    )
    ;; Verify aircraft is active
    (asserts! (get is-active plane) err-invalid-status)
    ;; Create manifest
    (map-set manifests
      { manifest-id: manifest-id }
      {
        aircraft-id: aircraft-id,
        pilot: pilot,
        manifest-master: tx-sender,
        load-number: load-number,
        planned-altitude-ft: planned-altitude-ft,
        exit-altitude-ft: u0,
        total-weight-kg: (get fuel-weight-kg plane),
        jumper-count: u0,
        status: status-open,
        created-at: block-height,
        takeoff-time: none,
        landing-time: none
      }
    )
    (var-set next-manifest-id (+ manifest-id u1))
    (ok manifest-id)
  )
)

;; Add jumper to manifest
(define-public (add-jumper-to-manifest
    (manifest-id uint)
    (jumper-id uint)
    (jump-type uint)
    (exit-order uint)
    (instructor-id (optional uint))
    (notes (string-ascii 200)))
  (let
    (
      (manifest (unwrap! (map-get? manifests { manifest-id: manifest-id }) err-not-found))
      (jumper (unwrap! (map-get? skydivers { jumper-id: jumper-id }) err-not-found))
      (plane (unwrap! (map-get? aircraft { aircraft-id: (get aircraft-id manifest) }) err-not-found))
      (new-jumper-count (+ (get jumper-count manifest) u1))
      (new-weight (+ (get total-weight-kg manifest) (get weight-kg jumper)))
    )
    ;; Verify manifest is open
    (asserts! (is-eq (get status manifest) status-open) err-manifest-closed)
    ;; Verify capacity
    (asserts! (<= new-jumper-count (get max-capacity plane)) err-capacity-exceeded)
    ;; Verify weight limit
    (asserts! (<= new-weight (get max-weight-kg plane)) err-weight-exceeded)
    ;; Verify certifications are current
    (asserts! (>= (get license-expiry jumper) block-height) err-certification-expired)
    (asserts! (>= (get medical-expiry jumper) block-height) err-certification-expired)
    (asserts! (>= (get reserve-repack-due jumper) block-height) err-certification-expired)
    ;; Add jumper to manifest slot
    (map-set manifest-slots
      { manifest-id: manifest-id, slot-number: new-jumper-count }
      {
        jumper-id: jumper-id,
        jump-type: jump-type,
        exit-order: exit-order,
        instructor-id: instructor-id,
        notes: notes
      }
    )
    ;; Update manifest totals
    (map-set manifests
      { manifest-id: manifest-id }
      (merge manifest {
        jumper-count: new-jumper-count,
        total-weight-kg: new-weight
      })
    )
    (ok true)
  )
)

;; Record weather conditions
(define-public (record-weather
    (manifest-id uint)
    (wind-speed-mph uint)
    (wind-direction-degrees uint)
    (temperature-celsius int)
    (cloud-ceiling-ft uint)
    (visibility-miles uint))
  (let
    (
      (manifest (unwrap! (map-get? manifests { manifest-id: manifest-id }) err-not-found))
    )
    ;; Verify caller is manifest master or authorized
    (asserts! (is-eq tx-sender (get manifest-master manifest)) err-unauthorized)
    ;; Record weather
    (map-set weather-records
      { manifest-id: manifest-id }
      {
        wind-speed-mph: wind-speed-mph,
        wind-direction-degrees: wind-direction-degrees,
        temperature-celsius: temperature-celsius,
        cloud-ceiling-ft: cloud-ceiling-ft,
        visibility-miles: visibility-miles,
        recorded-by: tx-sender,
        recorded-at: block-height
      }
    )
    (ok true)
  )
)

;; Update manifest status
(define-public (update-manifest-status
    (manifest-id uint)
    (new-status uint)
    (exit-altitude-ft uint))
  (let
    (
      (manifest (unwrap! (map-get? manifests { manifest-id: manifest-id }) err-not-found))
    )
    ;; Verify caller is manifest master
    (asserts! (is-eq tx-sender (get manifest-master manifest)) err-unauthorized)
    ;; Update status and altitude
    (map-set manifests
      { manifest-id: manifest-id }
      (merge manifest {
        status: new-status,
        exit-altitude-ft: exit-altitude-ft,
        takeoff-time: (if (is-eq new-status status-airborne) (some block-height) (get takeoff-time manifest)),
        landing-time: (if (is-eq new-status status-completed) (some block-height) (get landing-time manifest))
      })
    )
    (ok true)
  )
)

;; Report safety incident
(define-public (report-incident
    (manifest-id uint)
    (incident-number uint)
    (incident-type (string-ascii 50))
    (description (string-ascii 500))
    (jumper-id (optional uint))
    (severity uint))
  (let
    (
      (manifest (unwrap! (map-get? manifests { manifest-id: manifest-id }) err-not-found))
    )
    (map-set incidents
      { manifest-id: manifest-id, incident-number: incident-number }
      {
        reporter: tx-sender,
        incident-type: incident-type,
        description: description,
        jumper-id: jumper-id,
        severity: severity,
        reported-at: block-height
      }
    )
    (ok true)
  )
)

;; Update jumper jump count
(define-public (record-completed-jump (jumper-id uint))
  (let
    (
      (jumper (unwrap! (map-get? skydivers { jumper-id: jumper-id }) err-not-found))
    )
    (map-set skydivers
      { jumper-id: jumper-id }
      (merge jumper {
        total-jumps: (+ (get total-jumps jumper) u1),
        last-jump-date: block-height
      })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get aircraft details
(define-read-only (get-aircraft (aircraft-id uint))
  (map-get? aircraft { aircraft-id: aircraft-id })
)

;; Get skydiver profile
(define-read-only (get-skydiver (jumper-id uint))
  (map-get? skydivers { jumper-id: jumper-id })
)

;; Get manifest details
(define-read-only (get-manifest (manifest-id uint))
  (map-get? manifests { manifest-id: manifest-id })
)

;; Get manifest slot
(define-read-only (get-manifest-slot (manifest-id uint) (slot-number uint))
  (map-get? manifest-slots { manifest-id: manifest-id, slot-number: slot-number })
)

;; Get weather record
(define-read-only (get-weather (manifest-id uint))
  (map-get? weather-records { manifest-id: manifest-id })
)

;; Get incident report
(define-read-only (get-incident (manifest-id uint) (incident-number uint))
  (map-get? incidents { manifest-id: manifest-id, incident-number: incident-number })
)

;; Get complete manifest info
(define-read-only (get-complete-manifest (manifest-id uint))
  (ok {
    manifest: (unwrap! (map-get? manifests { manifest-id: manifest-id }) err-not-found),
    weather: (map-get? weather-records { manifest-id: manifest-id })
  })
)

;; Check if jumper certifications are current
(define-read-only (check-jumper-current (jumper-id uint))
  (let
    (
      (jumper (unwrap! (map-get? skydivers { jumper-id: jumper-id }) err-not-found))
    )
    (ok {
      license-current: (>= (get license-expiry jumper) block-height),
      medical-current: (>= (get medical-expiry jumper) block-height),
      reserve-current: (>= (get reserve-repack-due jumper) block-height)
    })
  )
)

;; Get next manifest ID
(define-read-only (get-next-manifest-id)
  (ok (var-get next-manifest-id))
)

;; Get next jumper ID
(define-read-only (get-next-jumper-id)
  (ok (var-get next-jumper-id))
)

;; Get next aircraft ID
(define-read-only (get-next-aircraft-id)
  (ok (var-get next-aircraft-id))
)
