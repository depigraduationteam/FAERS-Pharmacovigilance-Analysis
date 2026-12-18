USE Final_Project;
GO

DELETE FROM dbo.final
WHERE report_id IS NULL
   OR ISNULL(num_reactions, 0) > 20;
GO

UPDATE dbo.final
SET
    quarter              = NULLIF(TRIM(quarter), ''),
    serious_flags        = COALESCE(NULLIF(TRIM(serious_flags), ''), 'None / Unknown'),
    reactions            = NULLIF(TRIM(reactions), ''),
    reaction             = NULLIF(TRIM(reaction), ''),
    reaction_outcomes    = COALESCE(NULLIF(TRIM(reaction_outcomes), ''), 'Unknown'),
    outc_cod             = COALESCE(NULLIF(TRIM(outc_cod), ''), 'UNK'),
    outcome_label        = COALESCE(NULLIF(TRIM(outcome_label), ''), 'Unknown'),
    drug_count_category  = COALESCE(NULLIF(TRIM(drug_count_category), ''), 'Unknown'),
    drugname             = NULLIF(TRIM(drugname), ''),
    brand_name           = NULLIF(TRIM(brand_name), ''),
    drug_indication      = COALESCE(NULLIF(TRIM(drug_indication), ''), 'Unknown'),
    age_group            = COALESCE(NULLIF(TRIM(age_group), ''), 'Unknown'),
    patient_sex          = COALESCE(NULLIF(TRIM(patient_sex), ''), 'Unknown'),
    country              = COALESCE(NULLIF(TRIM(country), ''), 'Unknown');
GO


SELECT
    report_id,
    COALESCE(
        NULLIF(TRIM(
            CASE WHEN CHARINDEX(';', manufacturer) > 0
                 THEN LEFT(manufacturer, CHARINDEX(';', manufacturer) - 1)
                 ELSE manufacturer END
        ), ''),
        'Unknown'
    ) AS Manufacturer_Main,
    COALESCE(
        NULLIF(TRIM(
            CASE WHEN CHARINDEX(';', pharm_class) > 0
                 THEN LEFT(pharm_class, CHARINDEX(';', pharm_class) - 1)
                 ELSE pharm_class END
        ), ''),
        'Unknown'
    ) AS Pharm_Class_Main
FROM dbo.final;
GO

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
GO

WITH Base AS (
    SELECT
        CAST(serious AS INT) AS serious,
        CAST(is_fatal AS INT) AS is_fatal,
        CAST(is_hospitalized AS INT) AS is_hospitalized,
        CAST(is_life_threat AS INT) AS is_life_threat,
        CAST(is_disabling AS INT) AS is_disabling,
        CAST(num_drugs AS INT) AS num_drugs,
        patient_sex,
        age_group,
        country
    FROM dbo.final
)
SELECT
    COUNT(*) AS total_reports,
  
    CAST(100.0 * SUM(serious) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS serious_rate_pct,
    CAST(100.0 * SUM(is_fatal) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS fatal_rate_pct,
    CAST(100.0 * SUM(CASE WHEN serious = 1 AND is_fatal = 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS non_fatal_serious_pct,
    CAST(100.0 * SUM(is_hospitalized) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS hosp_rate_pct,
    CAST(100.0 * SUM(is_life_threat) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS life_threat_pct,
    CAST(100.0 * SUM(is_disabling) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS disability_pct,
    CAST(100.0 * SUM(CASE WHEN serious = 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS non_serious_pct,
    
    CAST(100.0 * SUM(CASE WHEN num_drugs >= 6 AND serious = 1 THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN num_drugs >= 6 THEN 1 ELSE 0 END), 0) AS DECIMAL(5,2)) AS poly_serious_rate_pct,

    CAST(100.0 * SUM(CASE WHEN patient_sex IN ('Unknown', '') OR patient_sex IS NULL
                           OR age_group IN ('Unknown', '') OR age_group IS NULL
                           OR country IN ('Unknown', '') OR country IS NULL THEN 1 ELSE 0 END)
         / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS unknown_demo_rate_pct
FROM Base;

SELECT
    patient_sex,
    COUNT(*) AS reports_cnt,
    CAST(100.0 * COUNT(*) / NULLIF(SUM(COUNT(*)) OVER(), 0) AS DECIMAL(6,2)) AS share_pct,
    CAST(100.0 * AVG(CAST(serious AS FLOAT)) AS DECIMAL(6,2)) AS serious_rate_pct,
    CAST(100.0 * AVG(CAST(is_fatal AS FLOAT)) AS DECIMAL(6,2)) AS fatal_rate_pct
FROM dbo.final
WHERE patient_sex IN ('Male', 'Female')
GROUP BY patient_sex;
