CREATE TABLE IF NOT EXISTS v03_risk_blocks (
  deployment text NOT NULL, slot bigint NOT NULL, blockhash text NOT NULL, manifest text NOT NULL,
  PRIMARY KEY (deployment, slot)
);
CREATE TABLE IF NOT EXISTS v03_risk_events (
  deployment text NOT NULL, signature text NOT NULL, log_index integer NOT NULL, slot bigint NOT NULL,
  kind text NOT NULL, payload jsonb NOT NULL, PRIMARY KEY (deployment, signature, log_index)
);
CREATE TABLE IF NOT EXISTS v03_risk_pages (
  deployment text NOT NULL, market bigint NOT NULL, shard integer NOT NULL, side integer NOT NULL,
  page_id bigint NOT NULL, incarnation numeric NOT NULL, address text NOT NULL,
  PRIMARY KEY (deployment, market, shard, side, page_id, incarnation), UNIQUE (deployment, address, incarnation)
);
CREATE TABLE IF NOT EXISTS v03_risk_cells (
  deployment text NOT NULL, address text NOT NULL, incarnation numeric NOT NULL, cell integer NOT NULL,
  generation numeric NOT NULL, PRIMARY KEY (deployment, address, incarnation, cell),
  FOREIGN KEY (deployment, address, incarnation) REFERENCES v03_risk_pages (deployment, address, incarnation)
);
CREATE TABLE IF NOT EXISTS v03_risk_members (
  deployment text NOT NULL, position text NOT NULL, domain text NOT NULL, market bigint NOT NULL, shard integer NOT NULL,
  sequence numeric NOT NULL, ref jsonb, address text, incarnation numeric, cell integer,
  PRIMARY KEY (deployment, position),
  FOREIGN KEY (deployment,address,incarnation,cell) REFERENCES v03_risk_cells (deployment,address,incarnation,cell)
);
CREATE INDEX IF NOT EXISTS v03_risk_members_by_cell ON v03_risk_members (deployment,address,incarnation,cell) WHERE ref IS NOT NULL;
CREATE OR REPLACE VIEW v03_risk_totals AS
SELECT c.deployment,c.address,c.incarnation,c.cell,c.generation,count(m.position)::integer AS members,
       coalesce(sum((m.ref->>'q')::numeric),0) AS q, coalesce(sum((m.ref->>'w')::numeric),0) AS w,
       coalesce(sum((m.ref->>'cash')::numeric),0) AS cash
FROM v03_risk_cells c LEFT JOIN v03_risk_members m ON m.deployment=c.deployment AND m.address=c.address
  AND m.incarnation=c.incarnation AND m.cell=c.cell AND (m.ref->>'generation')::numeric=c.generation
GROUP BY c.deployment,c.address,c.incarnation,c.cell,c.generation;

CREATE TABLE IF NOT EXISTS v03_receipt_balances (
  deployment text NOT NULL, receipt text NOT NULL, market bigint NOT NULL, domain text NOT NULL,
  members_remaining bigint NOT NULL, signed_remaining numeric NOT NULL,
  claim_reserved numeric NOT NULL, refund_reserved numeric NOT NULL, written_off numeric NOT NULL,
  finalized boolean NOT NULL DEFAULT false, sequence numeric NOT NULL,
  PRIMARY KEY (deployment, receipt)
);

CREATE TABLE IF NOT EXISTS v03_adl_authorizations (
  deployment text NOT NULL, permit_address text NOT NULL, market bigint NOT NULL, domain text NOT NULL,
  epoch numeric NOT NULL, evidence text NOT NULL, keeper text NOT NULL,
  close_signature text, closed_lots numeric, aggregate_notional numeric,
  PRIMARY KEY (deployment, permit_address),
  CHECK ((close_signature IS NULL AND closed_lots IS NULL AND aggregate_notional IS NULL)
      OR (close_signature IS NOT NULL AND closed_lots IS NOT NULL AND closed_lots > 0
          AND aggregate_notional IS NOT NULL AND aggregate_notional > 0))
);
