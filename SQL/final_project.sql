/* ============================================================
   FAERS / PharmaSafe - corrected version of final(1).sql
   Tested logic, not executed against your DB.
   Change ONE thing if needed: the weight expression (see 0).
   ============================================================ */

USE Final_Project;
GO

/* ------------------------------------------------------------
   0) DECIDE THE WEIGHT FIRST
   If dbo.final has one row per (report, drug, reaction) and a
   column rc = 1 only on the first row of each report, then
   COUNT(*) is NOT the number of reports. SUM(rc) is.
   Run this to find out:
       SELECT COUNT(*) AS rows_,
              COUNT(DISTINCT report_id) AS reports_,
              SUM(ISNULL(rc,1)) AS weighted_
       FROM dbo.final;
   If rows_ = weighted_ , keep w = 1 (one row per report).
   Otherwise keep w = ISNULL(rc,0).
   ------------------------------------------------------------ */
BEGIN TRANSACTION;

/* 1) remove invalid rows */
DELETE FROM dbo.final
WHERE report_id IS NULL
   OR ISNULL(num_reactions, 0) > 20;

/* 2) trim / fill text columns */
UPDATE dbo.final
SET
    quarter             = NULLIF(TRIM(quarter), ''),
    serious_flags       = COALESCE(NULLIF(TRIM(serious_flags), ''), 'None / Unknown'),
    reactions           = NULLIF(TRIM(reactions), ''),
    reaction            = NULLIF(TRIM(reaction), ''),
    reaction_outcomes   = COALESCE(NULLIF(TRIM(reaction_outcomes), ''), 'Unknown'),
    outc_cod            = COALESCE(NULLIF(TRIM(outc_cod), ''), 'UNK'),
    outcome_label       = COALESCE(NULLIF(TRIM(outcome_label), ''), 'Unknown'),
    drug_count_category = COALESCE(NULLIF(TRIM(drug_count_category), ''), 'Unknown'),
    drugname            = NULLIF(TRIM(drugname), ''),
    brand_name          = NULLIF(TRIM(brand_name), ''),
    drug_indication     = COALESCE(NULLIF(TRIM(drug_indication), ''), 'Unknown'),
    age_group           = COALESCE(NULLIF(TRIM(age_group), ''), 'Unknown'),
    patient_sex         = COALESCE(NULLIF(TRIM(patient_sex), ''), 'Unknown'),
    country             = COALESCE(NULLIF(TRIM(country), ''), 'Unknown');

/* 3) 0/1 flags */
UPDATE dbo.final
SET
    serious           = ISNULL(serious, 0),
    is_fatal          = ISNULL(is_fatal, 0),
    is_life_threat    = ISNULL(is_life_threat, 0),
    is_hospitalized   = ISNULL(is_hospitalized, 0),
    is_disabling      = ISNULL(is_disabling, 0),
    patient_recovered = ISNULL(patient_recovered, 0),
    num_reactions     = ISNULL(num_reactions, 0),
    num_drugs         = ISNULL(num_drugs, 0);

COMMIT TRANSACTION;
GO

/* ------------------------------------------------------------
   4) derived columns - as a VIEW, not a throwaway SELECT.
      The old script ran a SELECT and threw the result away,
      so Manufacturer_Main / Pharm_Class_Main never existed
      for Tableau or Power BI to use.
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW dbo.v_final AS
SELECT
    f.*,
    COALESCE(
        NULLIF(TRIM(
            CASE WHEN CHARINDEX(';', f.manufacturer) > 0
                 THEN LEFT(f.manufacturer, CHARINDEX(';', f.manufacturer) - 1)
                 ELSE f.manufacturer END
        ), ''),
        'Unknown'
    ) AS Manufacturer_Main,
    COALESCE(
        NULLIF(TRIM(
            CASE WHEN CHARINDEX(';', f.pharm_class) > 0
                 THEN LEFT(f.pharm_class, CHARINDEX(';', f.pharm_class) - 1)
                 ELSE f.pharm_class END
        ), ''),
        'Unknown'
    ) AS Pharm_Class_Main
FROM dbo.final AS f;
GO

/* ------------------------------------------------------------
   5) headline KPIs - WEIGHTED by rc
   ------------------------------------------------------------ */
WITH Base AS (
    SELECT
        CAST(serious AS INT)         AS serious,
        CAST(is_fatal AS INT)        AS is_fatal,
        CAST(is_hospitalized AS INT) AS is_hospitalized,
        CAST(is_life_threat AS INT)  AS is_life_threat,
        CAST(is_disabling AS INT)    AS is_disabling,
        CAST(num_drugs AS INT)       AS num_drugs,
        patient_sex,
        age_group,
        country,
        /* the weight. long format -> rc . one row per report -> replace this line with: CAST(1 AS FLOAT) AS w */
        CAST(ISNULL(rc, 0) AS FLOAT) AS w
    FROM dbo.final
)
SELECT
    CAST(SUM(w) AS INT) AS total_reports,

    CAST(100.0 * SUM(w * serious)         / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS serious_rate_pct,
    CAST(100.0 * SUM(w * is_fatal)        / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS fatal_rate_pct,
    CAST(100.0 * SUM(w * CASE WHEN serious = 1 AND is_fatal = 0 THEN 1 ELSE 0 END)
                                              / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS non_fatal_serious_pct,
    CAST(100.0 * SUM(w * is_hospitalized) / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS hosp_rate_pct,
    CAST(100.0 * SUM(w * is_life_threat)  / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS life_threat_pct,
    CAST(100.0 * SUM(w * is_disabling)    / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS disability_pct,
    CAST(100.0 * SUM(w * CASE WHEN serious = 0 THEN 1 ELSE 0 END)
                                              / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS non_serious_pct,

    /* polypharmacy: serious rate INSIDE the 6+ drug group */
    CAST(100.0 * SUM(w * CASE WHEN num_drugs >= 6 AND serious = 1 THEN 1 ELSE 0 END)
         / NULLIF(SUM(w * CASE WHEN num_drugs >= 6 THEN 1 ELSE 0 END), 0) AS DECIMAL(5,2)) AS poly_serious_rate_pct,

    CAST(100.0 * SUM(w * CASE WHEN patient_sex IN ('Unknown', '')
                                OR age_group   IN ('Unknown', '')
                                OR country     IN ('Unknown', '') THEN 1 ELSE 0 END)
         / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS unknown_demo_rate_pct
FROM Base;

/* ------------------------------------------------------------
   6) sex split - labelled as share of KNOWN sex
   ------------------------------------------------------------ */
SELECT
    patient_sex,
    CAST(SUM(ISNULL(rc, 1)) AS INT) AS reports_cnt,
    CAST(100.0 * SUM(ISNULL(rc, 1)) / NULLIF(SUM(SUM(ISNULL(rc, 1))) OVER (), 0) AS DECIMAL(6,2)) AS share_of_known_sex_pct,
    CAST(100.0 * SUM(ISNULL(rc, 1) * CAST(serious AS FLOAT)) / NULLIF(SUM(ISNULL(rc, 1)), 0) AS DECIMAL(6,2)) AS serious_rate_pct,
    CAST(100.0 * SUM(ISNULL(rc, 1) * CAST(is_fatal AS FLOAT)) / NULLIF(SUM(ISNULL(rc, 1)), 0) AS DECIMAL(6,2)) AS fatal_rate_pct
FROM dbo.final
WHERE patient_sex IN ('Male', 'Female')
GROUP BY patient_sex;
GO
