# Boat Registration System

Blockchain-based boat registration system for state agencies managing vessel registration, safety inspections, and navigation fee collection.

## Overview

Digitizes boat registration providing safety inspection tracking, fee management, and compliance verification for state maritime authorities.

## Real-World Application

States require boat registration for navigation - this provides:
- Digital registration records
- Safety inspection tracking  
- Navigation fee collection
- Owner transfer management
- Vessel compliance monitoring

## Features

- **Vessel Registration**: Register boats with hull ID, specifications
- **Safety Inspections**: Track inspection dates and compliance
- **Fee Management**: Record registration and renewal fees
- **Owner Transfers**: Manage ownership changes
- **Status Tracking**: Active, expired, suspended statuses

## Smart Contract

**vessel-registrar.clar**: Manages boat registration and safety tracking

## Getting Started

```bash
git clone https://github.com/ladeoyin811/boat-registration.git
cd boat-registration
npm install
clarinet check
```

## Usage

```clarity
;; Register vessel
(contract-call? .vessel-registrar register-vessel
  "ABC123456789"  ;; hull-identification-number
  "Sailboat"      ;; vessel-type
  u30             ;; length-feet
  u2020           ;; year-built
)

;; Record safety inspection
(contract-call? .vessel-registrar record-inspection
  u1              ;; vessel-id
  "INSP-2024-001" ;; inspection-id
  true            ;; passed
)
```

## License

MIT License

---

Built with Clarinet and Stacks blockchain.
