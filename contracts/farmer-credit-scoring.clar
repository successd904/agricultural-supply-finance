;; Farmer Credit Scoring Contract
;; Manages farmer creditworthiness assessment based on historical yield data,
;; handles crop production tracking with IoT sensor integration, processes
;; agricultural loan applications with automated underwriting, maintains 
;; farming history and sustainability metrics, and provides risk assessment
;; for agricultural investments.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1001))
(define-constant ERR_FARMER_NOT_FOUND (err u1002))
(define-constant ERR_INVALID_INPUT (err u1003))
(define-constant ERR_INSUFFICIENT_HISTORY (err u1004))
(define-constant ERR_LOAN_ALREADY_EXISTS (err u1005))
(define-constant ERR_LOAN_NOT_FOUND (err u1006))
(define-constant ERR_INVALID_AMOUNT (err u1007))
(define-constant ERR_CREDIT_SCORE_TOO_LOW (err u1008))
(define-constant ERR_ORACLE_UPDATE_FAILED (err u1009))

;; Minimum credit score for loan approval
(define-constant MIN_CREDIT_SCORE u600)

;; Maximum loan amount in microSTX
(define-constant MAX_LOAN_AMOUNT u1000000000000) ;; 1,000,000 STX

;; Data Variables
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var oracle-authorized principal CONTRACT_OWNER)
(define-data-var total-farmers uint u0)
(define-data-var total-loans-issued uint u0)
(define-data-var total-loan-volume uint u0)

;; Farmer Profile Structure
(define-map farmers 
    principal 
    {
        farmer-id: uint,
        registered-at: uint,
        farm-size-acres: uint,
        location-code: (string-ascii 10),
        primary-crops: (list 5 (string-ascii 20)),
        years-farming: uint,
        verified-kyc: bool,
        sustainability-score: uint,
        credit-score: uint,
        total-yield-history: uint,
        loan-defaults: uint,
        active-loans: uint
    }
)

;; Yield History Tracking
(define-map yield-records
    {farmer: principal, season: uint, crop: (string-ascii 20)}
    {
        expected-yield: uint,
        actual-yield: uint,
        yield-ratio: uint,
        quality-grade: uint,
        iot-verified: bool,
        weather-impact: uint,
        recorded-at: uint
    }
)

;; IoT Sensor Data Integration
(define-map iot-sensor-data
    {farmer: principal, sensor-id: (string-ascii 32)}
    {
        soil-moisture: uint,
        temperature: uint,
        humidity: uint,
        ph-level: uint,
        nutrient-levels: uint,
        last-updated: uint,
        data-reliability: uint
    }
)

;; Sustainability Metrics
(define-map sustainability-metrics
    principal
    {
        water-conservation-score: uint,
        soil-health-score: uint,
        biodiversity-score: uint,
        carbon-footprint-score: uint,
        organic-practices-score: uint,
        total-sustainability-score: uint,
        last-assessment: uint
    }
)

;; Loan Applications and Management
(define-map loan-applications
    {farmer: principal, loan-id: uint}
    {
        requested-amount: uint,
        approved-amount: uint,
        interest-rate: uint,
        loan-term-months: uint,
        purpose: (string-ascii 100),
        collateral-type: (string-ascii 50),
        collateral-value: uint,
        status: (string-ascii 20), ;; "pending", "approved", "active", "repaid", "defaulted"
        application-date: uint,
        approval-date: (optional uint),
        repayment-schedule: (list 36 uint),
        next-payment-due: uint,
        outstanding-balance: uint
    }
)

;; Investment Risk Profiles
(define-map risk-assessments
    principal
    {
        overall-risk-grade: (string-ascii 5), ;; "AAA", "AA", "A", "B", "C"
        default-probability: uint, ;; in basis points (0-10000)
        recommended-interest-rate: uint,
        max-loan-amount: uint,
        collateral-requirement: uint, ;; percentage of loan value
        assessment-date: uint,
        next-review-date: uint
    }
)

;; Oracle Data Storage for External Integrations
(define-map oracle-data
    {data-type: (string-ascii 32), farmer: principal}
    {
        value: uint,
        confidence-score: uint,
        source: (string-ascii 50),
        timestamp: uint,
        verified: bool
    }
)

;; Administrative Functions

;; Register a new farmer to the platform
(define-public (register-farmer 
    (farm-size uint)
    (location (string-ascii 10))
    (crops (list 5 (string-ascii 20)))
    (years-experience uint))
    (let ((farmer-id (+ (var-get total-farmers) u1)))
        (asserts! (> farm-size u0) ERR_INVALID_INPUT)
        (asserts! (> years-experience u0) ERR_INVALID_INPUT)
        
        (map-set farmers tx-sender
            {
                farmer-id: farmer-id,
                registered-at: block-height,
                farm-size-acres: farm-size,
                location-code: location,
                primary-crops: crops,
                years-farming: years-experience,
                verified-kyc: false,
                sustainability-score: u500, ;; Default score
                credit-score: u500, ;; Default score, will be calculated
                total-yield-history: u0,
                loan-defaults: u0,
                active-loans: u0
            }
        )
        
        (var-set total-farmers farmer-id)
        (ok farmer-id)
    )
)

;; Update farmer KYC verification status (admin only)
(define-public (verify-farmer-kyc (farmer principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        
        (map-set farmers farmer
            (merge (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND)
                   {verified-kyc: true}))
        (ok true)
    )
)

;; Record yield data for a farmer
(define-public (record-yield 
    (farmer principal)
    (season uint)
    (crop (string-ascii 20))
    (expected uint)
    (actual uint)
    (quality uint)
    (iot-verified bool))
    (begin
        (asserts! (or (is-eq tx-sender farmer) 
                     (is-eq tx-sender (var-get oracle-authorized))) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        (asserts! (and (> expected u0) (> actual u0)) ERR_INVALID_INPUT)
        
        (let ((yield-ratio (/ (* actual u1000) expected))) ;; Ratio in basis points
            (map-set yield-records 
                {farmer: farmer, season: season, crop: crop}
                {
                    expected-yield: expected,
                    actual-yield: actual,
                    yield-ratio: yield-ratio,
                    quality-grade: quality,
                    iot-verified: iot-verified,
                    weather-impact: u0, ;; To be updated by oracle
                    recorded-at: block-height
                }
            )
            
            ;; Update farmer's total yield history
            (map-set farmers farmer
                (merge (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND)
                       {total-yield-history: (+ (get total-yield-history 
                                                   (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND)) u1)}))
            
            (ok yield-ratio)
        )
    )
)

;; Update IoT sensor data
(define-public (update-iot-data
    (farmer principal)
    (sensor-id (string-ascii 32))
    (soil-moisture uint)
    (temperature uint)
    (humidity uint)
    (ph uint)
    (nutrients uint)
    (reliability uint))
    (begin
        (asserts! (or (is-eq tx-sender farmer) 
                     (is-eq tx-sender (var-get oracle-authorized))) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        
        (map-set iot-sensor-data
            {farmer: farmer, sensor-id: sensor-id}
            {
                soil-moisture: soil-moisture,
                temperature: temperature,
                humidity: humidity,
                ph-level: ph,
                nutrient-levels: nutrients,
                last-updated: block-height,
                data-reliability: reliability
            }
        )
        (ok true)
    )
)

;; Calculate and update farmer's credit score
(define-public (calculate-credit-score (farmer principal))
    (begin
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        
        (let (
            (farmer-data (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND))
            (sustainability (default-to {
                total-sustainability-score: u500,
                water-conservation-score: u0,
                soil-health-score: u0,
                biodiversity-score: u0,
                carbon-footprint-score: u0,
                organic-practices-score: u0,
                last-assessment: u0
            } (map-get? sustainability-metrics farmer)))
            
            ;; Base score calculation factors
            (experience-score (* (get years-farming farmer-data) u10))
            (history-score (* (get total-yield-history farmer-data) u20))
            (kyc-bonus (if (get verified-kyc farmer-data) u100 u0))
            (sustainability-bonus (/ (get total-sustainability-score sustainability) u10))
            (default-penalty (* (get loan-defaults farmer-data) u50))
            
            (calculated-score (if (>= (+ experience-score history-score kyc-bonus sustainability-bonus) default-penalty)
                                (- (+ experience-score history-score kyc-bonus sustainability-bonus) default-penalty)
                                u300)) ;; Minimum score
            
            (final-score (if (> calculated-score u850) u850 calculated-score)) ;; Cap at 850
        )
            
            ;; Update farmer's credit score
            (map-set farmers farmer
                (merge farmer-data {credit-score: final-score}))
            
            (ok final-score)
        )
    )
)

;; Apply for agricultural loan
(define-public (apply-for-loan
    (amount uint)
    (term-months uint)
    (purpose (string-ascii 100))
    (collateral-type (string-ascii 50))
    (collateral-value uint))
    (begin
        (asserts! (is-some (map-get? farmers tx-sender)) ERR_FARMER_NOT_FOUND)
        (asserts! (and (> amount u0) (<= amount MAX_LOAN_AMOUNT)) ERR_INVALID_AMOUNT)
        (asserts! (and (>= term-months u6) (<= term-months u36)) ERR_INVALID_INPUT)
        
        (let (
            (farmer-data (unwrap! (map-get? farmers tx-sender) ERR_FARMER_NOT_FOUND))
            (credit-score (get credit-score farmer-data))
            (loan-id (+ (var-get total-loans-issued) u1))
        )
            (asserts! (>= credit-score MIN_CREDIT_SCORE) ERR_CREDIT_SCORE_TOO_LOW)
            
            ;; Calculate interest rate based on credit score
            (let ((interest-rate (calculate-interest-rate credit-score)))
                (map-set loan-applications
                    {farmer: tx-sender, loan-id: loan-id}
                    {
                        requested-amount: amount,
                        approved-amount: u0,
                        interest-rate: interest-rate,
                        loan-term-months: term-months,
                        purpose: purpose,
                        collateral-type: collateral-type,
                        collateral-value: collateral-value,
                        status: "pending",
                        application-date: block-height,
                        approval-date: none,
                        repayment-schedule: (list),
                        next-payment-due: u0,
                        outstanding-balance: u0
                    }
                )
                
                (var-set total-loans-issued loan-id)
                (ok loan-id)
            )
        )
    )
)

;; Helper function to calculate interest rate based on credit score
(define-private (calculate-interest-rate (credit-score uint))
    (if (>= credit-score u800)
        u500  ;; 5% APR for excellent credit
        (if (>= credit-score u700)
            u750  ;; 7.5% APR for good credit
            (if (>= credit-score u600)
                u1000 ;; 10% APR for fair credit
                u1250 ;; 12.5% APR for poor credit
            )
        )
    )
)

;; Update sustainability metrics (oracle function)
(define-public (update-sustainability-metrics
    (farmer principal)
    (water-score uint)
    (soil-score uint)
    (biodiversity-score uint)
    (carbon-score uint)
    (organic-score uint))
    (begin
        (asserts! (is-eq tx-sender (var-get oracle-authorized)) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        
        (let ((total-score (/ (+ water-score soil-score biodiversity-score carbon-score organic-score) u5)))
            (map-set sustainability-metrics farmer
                {
                    water-conservation-score: water-score,
                    soil-health-score: soil-score,
                    biodiversity-score: biodiversity-score,
                    carbon-footprint-score: carbon-score,
                    organic-practices-score: organic-score,
                    total-sustainability-score: total-score,
                    last-assessment: block-height
                }
            )
            
            ;; Update farmer's sustainability score
            (map-set farmers farmer
                (merge (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND)
                       {sustainability-score: total-score}))
            
            (ok total-score)
        )
    )
)

;; Generate risk assessment for investors
(define-public (generate-risk-assessment (farmer principal))
    (begin
        (asserts! (is-some (map-get? farmers farmer)) ERR_FARMER_NOT_FOUND)
        
        (let (
            (farmer-data (unwrap! (map-get? farmers farmer) ERR_FARMER_NOT_FOUND))
            (credit-score (get credit-score farmer-data))
            (defaults (get loan-defaults farmer-data))
            (yield-history (get total-yield-history farmer-data))
        )
            (let (
                (risk-grade (calculate-risk-grade credit-score defaults))
                (default-prob (calculate-default-probability credit-score defaults yield-history))
                (max-loan (calculate-max-loan-amount credit-score (get farm-size-acres farmer-data)))
                (collateral-req (calculate-collateral-requirement risk-grade))
            )
                (map-set risk-assessments farmer
                    {
                        overall-risk-grade: risk-grade,
                        default-probability: default-prob,
                        recommended-interest-rate: (calculate-interest-rate credit-score),
                        max-loan-amount: max-loan,
                        collateral-requirement: collateral-req,
                        assessment-date: block-height,
                        next-review-date: (+ block-height u4320) ;; ~30 days
                    }
                )
                (ok risk-grade)
            )
        )
    )
)

;; Helper functions for risk assessment
(define-private (calculate-risk-grade (credit-score uint) (defaults uint))
    (if (and (>= credit-score u800) (is-eq defaults u0))
        "AAA"
        (if (and (>= credit-score u750) (<= defaults u1))
            "AA"
            (if (and (>= credit-score u700) (<= defaults u2))
                "A"
                (if (>= credit-score u600)
                    "B"
                    "C"
                )
            )
        )
    )
)

(define-private (calculate-default-probability (credit-score uint) (defaults uint) (history uint))
    (let (
        (base-prob (if (>= credit-score u800) u50
                      (if (>= credit-score u700) u150
                          (if (>= credit-score u600) u300
                              u500))))
        (default-penalty (* defaults u100))
        (history-bonus (if (>= history u10) u25 u0))
    )
        (if (>= (+ base-prob default-penalty) history-bonus)
            (- (+ base-prob default-penalty) history-bonus)
            u25) ;; Minimum 0.25% probability
    )
)

(define-private (calculate-max-loan-amount (credit-score uint) (farm-size uint))
    (let ((base-amount (* farm-size u100000))) ;; $100 per acre base
        (if (>= credit-score u800)
            (* base-amount u3)
            (if (>= credit-score u700)
                (* base-amount u2)
                base-amount
            )
        )
    )
)

(define-private (calculate-collateral-requirement (risk-grade (string-ascii 5)))
    (if (is-eq risk-grade "AAA")
        u80  ;; 80% collateral requirement
        (if (is-eq risk-grade "AA")
            u90
            (if (is-eq risk-grade "A")
                u100
                (if (is-eq risk-grade "B")
                    u120
                    u150 ;; 150% for C grade
                )
            )
        )
    )
)

;; Read-only functions for data retrieval

(define-read-only (get-farmer-profile (farmer principal))
    (map-get? farmers farmer)
)

(define-read-only (get-farmer-credit-score (farmer principal))
    (match (map-get? farmers farmer)
        farmer-data (ok (get credit-score farmer-data))
        ERR_FARMER_NOT_FOUND
    )
)

(define-read-only (get-yield-record (farmer principal) (season uint) (crop (string-ascii 20)))
    (map-get? yield-records {farmer: farmer, season: season, crop: crop})
)

(define-read-only (get-loan-application (farmer principal) (loan-id uint))
    (map-get? loan-applications {farmer: farmer, loan-id: loan-id})
)

(define-read-only (get-risk-assessment (farmer principal))
    (map-get? risk-assessments farmer)
)

(define-read-only (get-sustainability-metrics (farmer principal))
    (map-get? sustainability-metrics farmer)
)

(define-read-only (get-contract-stats)
    (ok {
        total-farmers: (var-get total-farmers),
        total-loans: (var-get total-loans-issued),
        total-volume: (var-get total-loan-volume)
    })
)

;; Administrative functions
(define-public (set-oracle-authorized (new-oracle principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (var-set oracle-authorized new-oracle)
        (ok true)
    )
)

(define-public (update-contract-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
        (var-set contract-admin new-admin)
        (ok true)
    )
)


;; title: farmer-credit-scoring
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

