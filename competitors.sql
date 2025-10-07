--- Check all data
SELECT *
FROM globaltrade..alltrade;


--- Table 1: Extract all bilateral trade data from 30 selected markets for 39 primary products

SELECT 
	year as year_trade,
	hscode4digit as products,
	country_iso3_code as market,
	partner_iso3_code as partners,
	SUM(import_value) as import
INTO globaltrade..biltrade30
FROM globaltrade.dbo.alltrade
WHERE country_iso3_code IN ('AGO', 'ARE', 'ARM', 'AUT', 'BHS', 'CHE', 'CMR', 'COG', 'ESP', 
							'FJI', 'FRA', 'GRC', 'HKG', 'IND', 'ITA', 'JAM', 'KAZ', 'KGZ', 
							'MDV', 'MEX', 'MNG', 'NPL', 'PAN', 'PHL', 'POL', 'RUS', 'SAU', 
							'SLB', 'TJK', 'VNM')
	   AND
	   hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
					    '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
				        '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
					    '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
						'6212', '6216', '6402', '6403', '6404', '6704', '9404')
GROUP BY year,hscode4digit, country_iso3_code, partner_iso3_code;

SELECT *
	FROM globaltrade..biltrade30
	ORDER BY import DESC;

--- Table 2: calculate competitiveness indicators of selected markets

WITH market_import AS (
	SELECT
		year_trade,
		market,
		products,
		SUM (import) as market_import 
	FROM globaltrade..biltrade30
	WHERE import > 0
	GROUP BY year_trade, market, products),

share AS (
	SELECT
		b.year_trade,
		b.market,
		b.products,
		b.partners,
		b.import*1.0/m.market_import as partner_share
	FROM biltrade30 b
	JOIN market_import m ON b.year_trade = m.year_trade AND 
						   b.market = m.market AND
						   b.products = m.products),

hhi_index AS (						
	SELECT
		year_trade,
		market,
		products,
		SUM(POWER(partner_share,2)) as hhi_index
	FROM share
	GROUP BY year_trade, market, products),
						
ranking_partners AS (
	SELECT
		year_trade,
		market,
		products,
		partners,
		import,
		RANK () OVER (PARTITION BY year_trade,
								   market,
								   products						   
					  ORDER BY import DESC) as partner_rank
	FROM biltrade30
	WHERE import > 0),

top3_partners AS (
	SELECT
		year_trade,
		market,
		products,
		partners,
		import
	FROM ranking_partners
	WHERE partner_rank <= 3),

table_top3 AS (
	SELECT
		t.year_trade,
		t.market,
		t.products,
		SUM(t.import) as top3_imports,
		m.market_import,
		ROUND(SUM(t.import)/m.market_import, 4) as top3_share
	FROM top3_partners t
	JOIN market_import m 
	ON t.year_trade = m.year_trade AND
	   t.market = m.market AND
	   t.products = m.products
	GROUP BY t.year_trade, t.market, t.products, m.market_import)

SELECT
	i.year_trade,
	i.market,
	i.products,
	i.hhi_index,
	t.market_import,
	t.top3_imports,
	t.top3_share
FROM hhi_index i
JOIN table_top3 t
	ON i.year_trade = t.year_trade AND
	   i.market = t.market AND
	   i.products = t.products
ORDER BY year_trade, market, products;

--- Table 3: Explore competitors based on subregion with additional data

DROP TABLE IF EXISTS #subregion
CREATE TABLE #subregion (
	code VARCHAR (50),
	subregion VARCHAR (50));
	
INSERT #subregion
SELECT 
	country_iso3_code,
	group_name
FROM globaltrade..country_loc
WHERE group_type = 'subregion';

select*
FROM #subregion;

SELECT
	b.year_trade,
	b.market,
	b.products,
	s.subregion as partner_subregion,
	SUM(b.import) total_import
FROM globaltrade..biltrade30 b
JOIN #subregion s ON b.partners = s.code
WHERE b.import > 0
GROUP BY b.year_trade, b.market, b.products, s.subregion
ORDER BY total_import DESC;

--- Table 4: Calculate import volatility of competitors on selected markets

SELECT
	market,
	products,
	partners,
	STDEV(import) as import_volatility
FROM biltrade30
WHERE import > 0
GROUP BY market, products, partners
ORDER BY market;

--- Table 5: 

WITH market_import AS (
	SELECT
		year_trade,
		market,
		products,
		SUM(import) as market_import
	FROM biltrade30
	GROUP BY year_trade, market, products),

partner_share AS (
SELECT
	b.year_trade,
	b.market,
	b.products,
	b.partners,
	b.import as import_from_partner,
	m.market_import,
	ROUND(b.import/m.market_import, 8) as partner_share
FROM biltrade30 b
JOIN market_import m
	ON b.year_trade = m.year_trade AND
	   b.market = m.market AND
	   b.products = m.products
WHERE b.import > 0
GROUP BY b.year_trade, b.market, b.products, b.partners, b.import, m.market_import),

world_import AS (
	SELECT
		year,
		hscode4digit,
		SUM(import_value) as world_import
	FROM globaltrade..alltrade
	GROUP BY year, hscode4digit),

world_share AS (
SELECT
	b.year_trade,
	b.market,
	b.products,
	b.partners,
	b.import as market_import,
	w.world_import,
	ROUND(b.import/w.world_import, 8) as share_from_world
FROM biltrade30 b
JOIN world_import w
	ON b.year_trade = w.year AND
	   b.products = w.hscode4digit
WHERE b.import > 0)

SELECT
	p.year_trade,
	p.market,
	p.products,
	p.partners,
	p.import_from_partner,
	p.market_import,
	p.partner_share,
	w.world_import,
	w.share_from_world
FROM partner_share p
JOIN world_share w
	ON p.year_trade = w.year_trade AND
	   p.market = w.market AND
	   p.products = w.products AND
	   p.partners = w.partners
ORDER BY year_trade, market, products, partners;

---

WITH world_export AS (
	SELECT
		year,
		hscode4digit,
		country_iso3_code,
		SUM(export_value) as total_export_world
	FROM globaltrade..alltrade
	GROUP BY year, hscode4digit, country_iso3_code)

SELECT
	year,
	hscode4digit,
	country_iso3_code,
	total_export_world,
	RANK() OVER(PARTITION BY year,
							 hscode4digit						 
				ORDER BY total_export_world DESC) as world_export_rank
FROM world_export
WHERE hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
		   '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
		   '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
		   '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
		   '6212', '6216', '6402', '6403', '6404', '6704', '9404')
ORDER BY year, hscode4digit, total_export_world DESC;

---

WITH destination AS (
	SELECT
		year as year_trade,
		hscode4digit as products,
		country_iso3_code as market,
		SUM(import_value) as market_import
	FROM globaltrade..alltrade
	WHERE country_iso3_code IN ('AGO', 'ARE', 'ARM', 'AUT', 'BHS', 'CHE', 'CMR', 'COG', 'ESP', 
			'FJI', 'FRA', 'GRC', 'HKG', 'IND', 'ITA', 'JAM', 'KAZ', 'KGZ', 'MDV', 
			'MEX', 'MNG', 'NPL', 'PAN', 'PHL', 'POL', 'RUS', 'SAU', 'SLB', 'TJK', 'VNM') AND
		  hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
		   '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
		   '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
		   '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
		   '6212', '6216', '6402', '6403', '6404', '6704', '9404')
	GROUP BY year, hscode4digit, country_iso3_code),

idn_export AS (
	SELECT
		year as year_trade,
		hscode4digit as products,
		partner_iso3_code as partners,
		SUM(export_value) as idn_export
	FROM globaltrade..alltrade
	WHERE country_iso3_code = 'IDN' AND
	      partner_iso3_code IN ('AGO', 'ARE', 'ARM', 'AUT', 'BHS', 'CHE', 'CMR', 'COG', 'ESP', 
			'FJI', 'FRA', 'GRC', 'HKG', 'IND', 'ITA', 'JAM', 'KAZ', 'KGZ', 'MDV', 
			'MEX', 'MNG', 'NPL', 'PAN', 'PHL', 'POL', 'RUS', 'SAU', 'SLB', 'TJK', 'VNM') AND
		  hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
		   '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
		   '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
		   '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
		   '6212', '6216', '6402', '6403', '6404', '6704', '9404')
	GROUP BY year, hscode4digit, partner_iso3_code),

ind_stat AS (
SELECT
	d.year_trade,
	d.products,
	d.market,
	d.market_import,
	i.idn_export
FROM destination d
LEFT JOIN idn_export i
	ON d.year_trade = i.year_trade AND
	   d.products = i.products AND
	   d.market = i.partners)

SELECT
	year_trade,
	products,
	market,
	market_import,
	idn_export,
	ROUND(idn_export/market_import, 8) idn_share
FROM ind_stat
GROUP BY year_trade, products, market, market_import, idn_export
ORDER BY year_trade, products, market;

---

WITH word_product_export AS (
	SELECT
		year as year_trade,
		hscode4digit,
		SUM (export_value) as world_product_export 
	FROM globaltrade..alltrade
	WHERE export_value > 0 AND
		   hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
		   '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
		   '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
		   '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
		   '6212', '6216', '6402', '6403', '6404', '6704', '9404')
	GROUP BY year, hscode4digit),

country_export AS (
	SELECT
		year as year_trade,
		hscode4digit,
		country_iso3_code,
		SUM (export_value) as country_export 
	FROM globaltrade..alltrade
	WHERE export_value > 0 AND
		   hscode4digit IN ('5113', '5202', '5203', '5205', '5206', '5210', '5402', '5403',
		   '5503', '5504', '5509', '5510', '5513', '5515', '5902', '6101',
		   '6102', '6103', '6104', '6105', '6106', '6110', '6111', '6112',
		   '6116', '6201', '6203', '6205', '6206', '6207', '6208', '6209',
		   '6212', '6216', '6402', '6403', '6404', '6704', '9404')
	GROUP BY year, hscode4digit, country_iso3_code),

country_share AS (
	SELECT
		c.year_trade,
		c.hscode4digit,
		c.country_iso3_code,
		c.country_export,
		p.world_product_export,
		c.country_export/p.world_product_export as country_share
	FROM country_export c
	JOIN word_product_export p ON c.year_trade = p.year_trade AND 
								  c.hscode4digit = P.hscode4digit
    GROUP BY c.year_trade, c.hscode4digit, c.country_iso3_code, c.country_export, p.world_product_export),

world_hhi_index AS (						
	SELECT
		year_trade,
		hscode4digit,
		SUM(POWER(country_share,2)) as hhi_index
	FROM country_share
	GROUP BY year_trade, hscode4digit),
						
world_ranking_country AS (
	SELECT
		year_trade,
		hscode4digit,
		country_export,
		RANK () OVER (PARTITION BY year_trade,
								   hscode4digit					   
					  ORDER BY country_export DESC) as world_rank
	FROM country_export),

top10_country AS (
	SELECT
		year_trade,
		hscode4digit,
		country_export
	FROM world_ranking_country
	WHERE world_rank <= 10),

table_top10 AS (
	SELECT
		t.year_trade,
		t.hscode4digit,
		SUM(t.country_export) as top10_exports,
		w.world_product_export,
		ROUND(SUM(t.country_export)/w.world_product_export, 4) as top10_share
	FROM top10_country t
	JOIN word_product_export w
	ON t.year_trade = w.year_trade AND
	   t.hscode4digit = w.hscode4digit
	GROUP BY t.year_trade, t.hscode4digit, w.world_product_export)

SELECT
	i.year_trade,
	i.hscode4digit,
	i.hhi_index,
	t.world_product_export,
	t.top10_exports,
	t.top10_share
FROM world_hhi_index i
JOIN table_top10 t
	ON i.year_trade = t.year_trade AND
	   i.hscode4digit = t.hscode4digit
ORDER BY year_trade, hscode4digit;
