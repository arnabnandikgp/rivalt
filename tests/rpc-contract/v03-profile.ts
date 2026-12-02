import { v03QuoteUnits } from "@rivalt/sdk/v03-preparation";

// Each signed run starts a fresh bank. Bind expected state, signatures and replay to its selected binary.
const profile = process.env.RIVALT_V03_FINE ?? "0";
if (profile !== "0" && profile !== "1")
  throw Error("Invalid local fine funding profile");
export const clearingSchema = profile === "1" ? 2 : 1;
export const quoteUnits = v03QuoteUnits(clearingSchema);
