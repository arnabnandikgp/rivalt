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
export const clearingSchema =
  cohort === "1" ? 4 : exact === "1" ? 3 : profile === "1" ? 2 : 1;
export const quoteUnits = v03QuoteUnits(clearingSchema);
