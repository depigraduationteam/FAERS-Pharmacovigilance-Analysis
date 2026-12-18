USE Final_Project;
GO

BEGIN TRANSACTION;

DELETE FROM dbo.final
WHERE report_id IS NULL
   OR ISNULL(num_reactions, 0) > 20;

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

        CAST(1 AS FLOAT) AS w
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

    CAST(100.0 * SUM(w * CASE WHEN num_drugs >= 6 AND serious = 1 THEN 1 ELSE 0 END)
         / NULLIF(SUM(w * CASE WHEN num_drugs >= 6 THEN 1 ELSE 0 END), 0) AS DECIMAL(5,2)) AS poly_serious_rate_pct,

    CAST(100.0 * SUM(w * CASE WHEN patient_sex IN ('Unknown', '')
                                OR age_group   IN ('Unknown', '')
                                OR country     IN ('Unknown', '') THEN 1 ELSE 0 END)
         / NULLIF(SUM(w), 0) AS DECIMAL(5,2)) AS unknown_demo_rate_pct
FROM Base;

SELECT
    patient_sex,
    COUNT(*) AS reports_cnt,
    CAST(100.0 * COUNT(*) / NULLIF(SUM(COUNT(*)) OVER (), 0) AS DECIMAL(6,2)) AS share_of_known_sex_pct,
    CAST(100.0 * SUM(CAST(serious AS FLOAT)) / NULLIF(COUNT(*), 0) AS DECIMAL(6,2)) AS serious_rate_pct,
    CAST(100.0 * SUM(CAST(is_fatal AS FLOAT)) / NULLIF(COUNT(*), 0) AS DECIMAL(6,2)) AS fatal_rate_pct
FROM dbo.final
WHERE patient_sex IN ('Male', 'Female')
GROUP BY patient_sex;
GO
