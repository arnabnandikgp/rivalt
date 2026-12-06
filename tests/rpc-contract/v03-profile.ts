import { v03QuoteUnits } from "@rivalt/sdk/v03-preparation";

// Each signed run starts a fresh bank. Bind expected state, signatures and replay to its selected binary.
const profile = process.env.RIVALT_V03_FINE ?? "0";
if (profile !== "0" && profile !== "1")
  throw Error("Invalid local fine funding profile");
const exact = process.env.RIVALT_V03_EXACT_LANE ?? "0";
if (!["0", "1"].includes(exact) || (exact === "1" && profile !== "1"))
  throw Error("Exact lane cash requires the fresh fine-index deployment");
const cohort = process.env.RIVALT_V03_COHORT_PAGES ?? "0";
if (!["0", "1"].includes(cohort) || (cohort === "1" && exact !== "1"))
  throw Error("Cohort pages require exact funded lane cash");
const cross = process.env.RIVALT_V03_CROSS_SESSIONS ?? "0";
if (!["0", "1"].includes(cross) || (cross === "1" && cohort !== "1"))
  throw Error("Cross liquidation requires the fresh schema-5 deployment");
const orders = process.env.RIVALT_V03_DURABLE_INTENTS ?? "0";
if (!["0","1"].includes(orders) || (orders === "1" && cross !== "1"))
  throw Error("Durable orders require schema 6 with cross sessions");
export const unified = process.env.RIVALT_UNIFIED === "1";
if(unified && orders !== "1") throw Error("Unified qualification requires all preceding financial features");
export const clearingSchema = unified ? 7 : orders === "1" ? 6 : cross === "1" ? 5 :
  cohort === "1" ? 4 : exact === "1" ? 3 : profile === "1" ? 2 : 1;
export const quoteUnits = v03QuoteUnits(clearingSchema);
