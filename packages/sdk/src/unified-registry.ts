import {
  address,
  getAddressEncoder,
  getBase58Decoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  type Address,
} from "@solana/kit";
import * as u from "./generatedUnified/index.js";
import { fromBase64, type UserRpc } from "./wallet-client.js";
import { readCoherentAccounts } from "./coherent-accounts.js";
import type { V03NomineeAccounts } from "./v03-execution.js";

/** Discover all listed schema-7 lanes for one market before applying financial screening.
 * Re-read these accounts in the final preview at or after the returned bank slot.
 */
export async function discoverMarketLanes(
  rpc: Pick<UserRpc, "call">,
  domain: Address,
  market: number,
) {
  if (!Number.isSafeInteger(market) || market < 0 || market > 0xffff_ffff)
    throw RangeError("Invalid market ID");
  const program = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    base58 = getBase58Decoder();
  const index = getU32Encoder(),
    key = getAddressEncoder(),
    mid = index.encode(market),
    shard = getU16Encoder().encode(0);
  const response = await rpc.call("getProgramAccounts", [
    program,
    {
      commitment: "confirmed",
      withContext: true,
      encoding: "base64",
      filters: [
        { dataSize: u.getMakerLaneSize() },
        {
          memcmp: {
            offset: 0,
            bytes: base58.decode(u.MAKER_LANE_DISCRIMINATOR),
          },
        },
        { memcmp: { offset: 42, bytes: base58.decode(mid) } },
      ],
    },
  ]);
  const floor = BigInt(response.context.slot);
  const lanes = response.value.map(
    (r: {
      pubkey: string;
      account: { owner: string; executable: boolean; data: [string, string] };
    }) => {
      if (
        r.account.owner !== program ||
        r.account.executable ||
        r.account.data[1] !== "base64"
      )
        throw Error("Invalid maker lane owner");
      const lane = u
        .getMakerLaneDecoder()
        .decode(fromBase64(r.account.data[0]));
      if (
        lane.market !== market ||
        lane.version !== 7 ||
        !lane.discriminator.every((v, i) => v === u.MAKER_LANE_DISCRIMINATOR[i])
      )
        throw Error("Invalid maker lane identity");
      return { address: address(r.pubkey), lane };
    },
  ) as { address: Address; lane: u.MakerLane }[];
  if (!lanes.length)
    return { slot: floor, nominees: [] as V03NomineeAccounts[] };
  const registrations = await readCoherentAccounts(
    rpc,
    lanes.map((m) => m.lane.registration),
    "confirmed",
    floor,
  );
  const nominees: V03NomineeAccounts[] = [];
  for (const [i, m] of lanes.entries()) {
    const account = registrations.value[i];
    if (
      !account ||
      account.owner !== program ||
      account.executable ||
      account.data[1] !== "base64"
    )
      throw Error("Invalid maker registration");
    const r = u
      .getMakerRegistrationDecoder()
      .decode(fromBase64(account.data[0]));
    if (
      r.version !== 7 ||
      !r.discriminator.every(
        (v, j) => v === u.MAKER_REGISTRATION_DISCRIMINATOR[j],
      )
    )
      throw Error("Invalid maker schema");
    const pda = async (
      programAddress: Address,
      ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
    ) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];
    const id = index.encode(r.id),
      margin = await pda(program, "margin", key.encode(r.owner), id);
    const position = await pda(program, "iso", key.encode(margin), mid, shard);
    const registration = await pda(program, "maker", id),
      lane = await pda(program, "maker_cap", id, mid, shard);
    const book = await pda(
      r.producer,
      "book",
      key.encode(r.owner),
      key.encode(position),
    );
    const price = await pda(r.producer, "price", key.encode(book));
    if (
      r.domain !== domain ||
      r.margin !== margin ||
      m.address !== lane ||
      m.lane.registration !== registration ||
      m.lane.position !== position ||
      m.lane.book !== book ||
      m.lane.price !== price
    )
      throw Error("Inconsistent maker lane binding");
    if (r.active === 1 && m.lane.active === 1)
      nominees.push({
        id: r.id,
        registration,
        lane,
        position,
        record: await pda(program, "exec", key.encode(position)),
        book,
        price,
        producer: r.producer,
        programData: r.programData,
      });
  }
  nominees.sort((a, b) => a.id - b.id);
  if (nominees.some((n, i) => i > 0 && n.id === nominees[i - 1].id))
    throw Error("Duplicate funded maker registration");
  return { slot: BigInt(registrations.context.slot), nominees };
}
