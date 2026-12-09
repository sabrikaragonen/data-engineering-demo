/* @bruin
name: gold.dim_transfer_partner_team
type: duckdb.sql
materialization:
  type: view
depends:
- gold.dim_team
columns:
- name: transfer_partner_team_sk
  checks:
  - name: not_null
  - name: unique
- name: transfer_partner_team_name
  checks:
  - name: not_null
@bruin */

-- Role-playing view over dim_team: the other club in a transfer (selling club
-- when we sign, buying club when we sell). Parallel to dim_opponent_team.
SELECT
    team_sk      AS transfer_partner_team_sk,
    team_id      AS transfer_partner_team_id,
    team_name    AS transfer_partner_team_name,
    team_country AS transfer_partner_team_country,
    team_logo    AS transfer_partner_team_logo,
    _source      AS _source
FROM gold.dim_team
