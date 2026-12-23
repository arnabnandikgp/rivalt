import { getV03IsolatedDecoder as release } from "@rivalt/sdk/v03-preparation";

// A separate bank image adds exactly one Borsh bool after the release prefix.
// Preserve the real SDK decoder and all its checks in the control.
export function getV03IsolatedDecoder(schema: number) {
  const decoder = release(schema);
  if (process.env.RIVALT_GPR3 !== "pilot") return decoder;
  return {
    ...decoder,
    decode(bytes: Parameters<typeof decoder.decode>[0]) {
      if (
        schema !== 7 ||
        bytes.length !== decoder.fixedSize + 1 ||
        bytes[decoder.fixedSize] > 1
      )
        throw RangeError("Invalid research position");
      return decoder.decode(bytes.slice(0, decoder.fixedSize));
    },
  };
}
