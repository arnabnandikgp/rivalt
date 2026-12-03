import { getBase58Decoder, type Address, type Instruction } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTokenDecoder, TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";
import * as c from "@rivalt/sdk";
import { quoteCanonical } from "@rivalt/sdk";
import {
  account,
  key,
  LocalChain,
  SubmissionRefused,
  type SignedOriginal,
  marketAccounts,
  shard,
  traderAccounts,
  uiOrigin,
  walletAccount,
  type Market,
  type Venue,
} from "./chain.js";

export class DemoTrader {
  private constructor(
    readonly chain: LocalChain,
    readonly venue: Venue,
    readonly owner: Keypair,
  ) {}
  static async connect() {
    if (location.origin !== uiOrigin)
      throw Error("The demo wallet requires the local Rivalt origin");
    const response = await fetch("/demo/config", { cache: "no-store" });
    if (!response.ok) throw Error("Local venue unavailable");
    const venue: Venue = await response.json(),
      chain = new LocalChain();
    const domain = await account("domain", shard),
      signing = await account("sign", key(domain));
    if (
      venue.program !== c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS ||
      venue.domain !== domain ||
      venue.signing !== signing ||
      venue.genesis !== (await chain.rpc.call("getGenesisHash"))
    )
      throw Error("Unexpected clearing deployment");
    const binding = c
      .getOrderSigningDomainDecoder()
      .decode(await chain.read(signing));
    const config = c.getDomainDecoder().decode(await chain.read(domain));
    if (
      binding.version !== 6 ||
      binding.signatureVersion !== 6 ||
      binding.domain !== domain ||
      getBase58Decoder().decode(binding.genesis) !== venue.genesis ||
      config.version !== 6 ||
      config.mint !== venue.mint ||
      config.vault !== venue.vault ||
      venue.ledger !== (await account("cash", shard, shard)) ||
      venue.vaultAuthority !== (await account("vault_auth", shard, shard))
    )
      throw Error("Invalid schema-6 custody or signing domain");
    if (
      venue.markets.length !== 2 ||
      !venue.markets.every((m, i) => m.id === i)
    )
      throw Error("Unexpected demo markets");
    for (const market of venue.markets) {
      for (const [field, value] of Object.entries(
        await marketAccounts(market.id),
      ))
        if (market[field as keyof Market] !== value)
          throw Error("Wrong market address");
    }
    const storage = "rivalt/demo/wallet/" + venue.genesis,
      saved = sessionStorage.getItem(storage);
    const owner = saved
      ? await Keypair.fromSecretKey(Uint8Array.from(JSON.parse(saved)))
      : await Keypair.generate();
    if (!saved)
      sessionStorage.setItem(storage, JSON.stringify([...owner.secretKey]));
    return new DemoTrader(chain, venue, owner);
  }
  private async accounts(m: Market) {
    const { domain, ledger, vault, vaultAuthority, mint } = this.venue,
      owner = this.owner;
    return {
      ...(await traderAccounts(owner.address, m.id)),
      owner,
      domain,
      ledger,
      vault,
      vaultAuthority,
      mint,
      wallet: await walletAccount(owner.address, mint),
    };
  }
  async balances(m: Market) {
    const a = await this.accounts(m);
    const [wallet, margin, position, risk] = await Promise.all([
      this.chain.bytes(a.wallet, TOKEN_PROGRAM_ADDRESS),
      this.chain.bytes(a.margin, this.venue.program),
      this.chain.bytes(a.position, this.venue.program),
      this.chain.read(m.risk),
    ]);
    const ip = position ? c.getV03IsolatedDecoder(6).decode(position) : null;
    return {
      wallet: wallet ? getTokenDecoder().decode(wallet).amount : 0n,
      margin: margin ? c.getV03MarginDecoder(6).decode(margin).cash : 0n,
      cash: ip?.cash ?? 0n,
      lots: ip?.core.q ?? 0n,
      mark: c.getV03MarketRiskEntryDecoder(6).decode(risk).price,
    };
  }
  async fund() {
    const result = await fetch("/demo/fund/" + this.owner.address, {
      method: "POST",
    });
    const value = await result.json();
    if (!result.ok) throw Error(String(value.error));
    return String(value.signature);
  }
  private get pendingKey() {
    return (
      "rivalt/demo/pending/" + this.venue.genesis + "/" + this.owner.address
    );
  }
  get pending(): SignedOriginal | undefined {
    const raw = sessionStorage.getItem(this.pendingKey);
    return raw ? JSON.parse(raw) : undefined;
  }
  private async resolve(submit: () => Promise<string>) {
    try {
      const signature = await submit();
      sessionStorage.removeItem(this.pendingKey);
      return signature;
    } catch (e) {
      if (e instanceof SubmissionRefused)
        sessionStorage.removeItem(this.pendingKey);
      throw e;
    }
  }
  async resume() {
    const pending = this.pending;
    if (!pending) throw Error("No pending transaction");
    return this.resolve(() => this.chain.confirmOriginal(pending));
  }
  private async submit(
    instructions: Instruction[],
    onSigned: (signature: string) => void,
  ) {
    if (this.pending)
      throw Error("Check the pending transaction before signing another");
    const table = await this.chain.lookup(this.venue.table);
    return this.resolve(() =>
      this.chain.send(
        this.owner,
        instructions,
        [],
        [table],
        (signature, original) => {
          sessionStorage.setItem(this.pendingKey, JSON.stringify(original));
          onSigned(signature);
        },
      ),
    );
  }
  async deposit(
    m: Market,
    amount: bigint,
    onSigned: (signature: string) => void,
  ) {
    if (amount <= 0n) throw Error("Enter a positive deposit");
    const a = await this.accounts(m),
      ix: Instruction[] = [];
    if (!(await this.chain.bytes(a.margin, this.venue.program))) {
      ix.push(
        c.getCreateMarginInstruction({ ...a, id: m.id, mode: 0 }),
        c.getCreateIsolatedPositionInstruction({
          ...a,
          market: m.market,
          subId: 0,
        }),
        c.getPreparePositionRecordInstruction({
          ...a,
          payer: this.owner,
          layout: m.layout,
        }),
      );
    }
    ix.push(
      c.getDepositInstruction({ ...a, amount }),
      c.getMoveIsolatedCashInstruction({ ...a, amount, toPosition: true }),
    );
    return this.submit(ix, onSigned);
  }
  async withdraw(
    m: Market,
    amount: bigint,
    onSigned: (signature: string) => void,
  ) {
    if (amount <= 0n) throw Error("Enter a positive withdrawal");
    const a = await this.accounts(m);
    const [record, position, risk, margin, layout] = await Promise.all([
      this.chain
        .read(a.record)
        .then((b) => c.getExecutionRecordDecoder().decode(b)),
      this.chain
        .read(a.position)
        .then((b) => c.getV03IsolatedDecoder(6).decode(b)),
      this.chain
        .read(m.risk)
        .then((b) => c.getV03MarketRiskEntryDecoder(6).decode(b)),
      this.chain.read(a.margin).then((b) => c.getV03MarginDecoder(6).decode(b)),
      this.chain.read(m.layout).then((b) => c.getRiskLayoutDecoder().decode(b)),
    ]);
    const release = amount > margin.cash ? amount - margin.cash : 0n;
    const instructions: Instruction[] = [];
    if (release) {
      const leg = position.core,
        scale = c.v03QuoteUnits(6).perAtom;
      const checkpoint = leg.q * risk.fundingIndex;
      const realized = leg.trading + leg.funding + leg.checkpoint - checkpoint;
      const debt = realized < 0n ? -realized : 0n;
      const cash = position.cash - release - (debt + scale - 1n) / scale;
      if (cash < leg.reservations)
        throw Error("Insufficient unreserved collateral");
      const oldPage: c.RiskPage | undefined = record.indexed
        ? {
            market: m.id,
            shard: record.shard,
            side: record.side === 0 ? "long" : "short",
            index: record.pageId,
          }
        : undefined;
      const plan = c.prepareIsolatedPages(
        [
          {
            market: m.id,
            shard: record.shard,
            width: layout.tickWidth,
            position: {
              ...leg,
              cash,
              fundedRemainder: position.fundedRemainder,
              checkpoint,
              trading: realized + debt,
              funding: 0n,
            },
            delta: [0n, 0n],
            price: [risk.price, risk.price],
            funding: [risk.fundingIndex, risk.fundingIndex],
            feeCeiling: 0n,
            oldPage,
          },
        ],
        2,
        6,
      );
      if (plan.kind !== "prepared")
        throw Error("Unable to identify withdrawal risk pages");
      const pages = await Promise.all(plan.pages.map(c.riskPageAddress));
      instructions.push(
        c.withWithdrawalAccounts(
          c.getReleasePositionCashInstruction({
            ...a,
            layout: m.layout,
            amount: release,
          }),
          [
            {
              id: m.id,
              state: m.marketState,
              risk: m.risk,
              settlement: debt ? m.settlement : undefined,
            },
          ],
          pages,
        ),
      );
    }
    instructions.push(c.getWithdrawInstruction({ ...a, amount }));
    return this.submit(instructions, onSigned);
  }
  async trade(
    m: Market,
    buy: boolean,
    quantity: bigint,
    allIn: bigint,
    maxFee: bigint,
    onSigned: (signature: string) => void,
  ) {
    if (quantity <= 0n || allIn < 0n || maxFee < 0n)
      throw Error("Invalid signed order limits");
    const a = await this.accounts(m);
    const [margin, trader, record, layout, risk, binding] = await Promise.all([
      this.chain.read(a.margin).then((b) => c.getV03MarginDecoder(6).decode(b)),
      this.chain
        .read(a.position)
        .then((b) => c.getV03IsolatedDecoder(6).decode(b)),
      this.chain
        .read(a.record)
        .then((b) => c.getExecutionRecordDecoder().decode(b)),
      this.chain.read(m.layout).then((b) => c.getRiskLayoutDecoder().decode(b)),
      this.chain
        .read(m.risk)
        .then((b) => c.getV03MarketRiskEntryDecoder(6).decode(b)),
      this.chain
        .read(this.venue.signing)
        .then((b) => c.getOrderSigningDomainDecoder().decode(b)),
    ]);
    const quotes = await Promise.all(
      m.nominees.map(async (n) => {
        const [registration, lane, book, price, ip, execution] =
          await Promise.all([
            this.chain
              .read(n.registration)
              .then((b) => c.getMakerRegistrationDecoder().decode(b)),
            this.chain
              .read(n.lane)
              .then((b) => c.getMakerLaneDecoder().decode(b)),
            this.chain
              .read(n.book, n.producer)
              .then((b) => c.maker.getBookDecoder().decode(b)),
            this.chain
              .read(n.price, n.producer)
              .then((b) => c.maker.getPriceDecoder().decode(b)),
            this.chain
              .read(n.position)
              .then((b) => c.getV03IsolatedDecoder(6).decode(b)),
            this.chain
              .read(n.record)
              .then((b) => c.getExecutionRecordDecoder().decode(b)),
          ]);
        if (
          registration.producer !== n.producer ||
          registration.programData !== n.programData ||
          registration.domain !== a.domain ||
          registration.id !== n.id ||
          lane.registration !== n.registration ||
          lane.position !== n.position ||
          lane.book !== n.book ||
          lane.price !== n.price ||
          book.market !== m.market ||
          book.capital !== n.position ||
          price.book !== n.book
        )
          throw Error("Invalid maker account binding");
        const shape = {
          ...book.shape,
          bids: book.shape.bids.slice(0, book.shape.bidCount),
          asks: book.shape.asks.slice(0, book.shape.askCount),
        };
        const consumed = buy ? lane.consumedAsk : lane.consumedBid,
          levels = buy ? shape.asks : shape.bids;
        const depth = (levels.at(-1)?.endLots ?? 0n) - consumed;
        const capacity = buy
          ? lane.baseLimit + ip.core.q
          : lane.baseLimit - ip.core.q;
        const size = [quantity, depth, capacity].reduce((x, y) =>
          x < y ? x : y,
        );
        const gross =
          size > 0n
            ? quoteCanonical(
                shape,
                price.anchor,
                buy ? 0 : 1,
                size,
                ip.core.q,
                consumed,
                800,
              ).gross
            : 0n;
        return {
          n,
          ip,
          execution,
          anchor: price.anchor,
          id: n.id,
          quantity: size,
          gross,
          candidate: {
            id: n.id,
            authorityEpoch: registration.authorityEpoch,
            controlEpoch: book.structuralEpoch,
            shapeEpoch: book.structuralEpoch,
            depthEpoch: lane.depthEpoch,
            exactLots: 0n,
          },
        };
      }),
    );
    const ids = c.shortlistV03(quotes, buy, quantity);
    const selected = quotes
      .filter((q) => ids.includes(q.id))
      .sort((x, y) => x.id - y.id);
    if (!selected.length) throw Error("No executable maker depth");
    const oldPage = (r: c.ExecutionRecord): c.RiskPage | undefined =>
      r.indexed
        ? {
            market: m.id,
            side: r.side === 0 ? "long" : "short",
            shard: r.shard,
            index: r.pageId,
          }
        : undefined;
    const participant = (
      ip: typeof trader,
      r: c.ExecutionRecord,
      delta: readonly [bigint, bigint],
      feeCeiling: bigint,
    ): c.IsolatedBounds => ({
      market: m.id,
      shard: r.shard,
      width: layout.tickWidth,
      position: {
        ...ip.core,
        cash: ip.cash,
        fundedRemainder: "fundedRemainder" in ip ? ip.fundedRemainder : 0n,
      },
      oldPage: oldPage(r),
      delta,
      feeCeiling,
      funding: [risk.fundingIndex, risk.fundingIndex],
      // Demo publications are immutable flat shapes with zero spread and skew.
      price: [
        selected.reduce(
          (n, q) => (n < q.anchor ? n : q.anchor),
          selected[0].anchor,
        ) * 1_000_000n,
        selected.reduce(
          (n, q) => (n > q.anchor ? n : q.anchor),
          selected[0].anchor,
        ) * 1_000_000n,
      ],
    });
    const delta = buy ? quantity : -quantity;
    const plan = c.prepareIsolatedPages(
      [
        participant(trader, record, [delta, delta], maxFee),
        ...selected.map((x) =>
          participant(
            x.ip,
            x.execution,
            buy ? [-quantity, 0n] : [0n, quantity],
            0n,
          ),
        ),
      ],
      16,
      6,
    );
    if (plan.kind !== "prepared")
      throw Error("Order requires a narrower page range");
    const slot = await this.chain.rpc.call("getSlot", [
      { commitment: "confirmed" },
    ]);
    const ix = await c.buildV03MarketOrder(
      "best",
      {
        ...m,
        ...a,
        signer: this.owner,
        signing: this.venue.signing,
        intent: {
          schema: 6,
          signatureVersion: 6,
          genesis: binding.genesis,
          market: m.id,
          buy,
          quantity,
          allIn,
          maxFee,
          expectedMarginSequence: margin.sequence,
          expectedSequence: record.sequence,
          expectedGeneration: trader.core.generation,
          nonce: record.orderNonce,
          expirySlot: BigInt(slot) + 300n,
          expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 60n,
          candidates: selected.map((q) => q.candidate),
        },
      },
      {
        traderPosition: a.position,
        nominees: selected.map((q) => q.n),
        pages: plan.pages,
      },
    );
    return this.submit([ix], onSigned);
  }
}
