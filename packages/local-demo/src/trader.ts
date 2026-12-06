import { address, getBase58Decoder, type Address, type Instruction } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTokenDecoder, TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";
import * as c from "@rivalt/sdk";
import { getBindingPublicationDecoder, BINDING_PUBLICATION_DISCRIMINATOR } from "@rivalt/sdk/unified";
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
      ![6, 7].includes(venue.schema ?? 6) ||
      binding.version !== (venue.schema ?? 6) ||
      binding.signatureVersion !== (venue.schema ?? 6) ||
      binding.domain !== domain ||
      getBase58Decoder().decode(binding.genesis) !== venue.genesis ||
      config.version !== (venue.schema ?? 6) ||
      config.mint !== venue.mint ||
      config.vault !== venue.vault ||
      venue.ledger !== (await account("cash", shard, shard)) ||
      venue.vaultAuthority !== (await account("vault_auth", shard, shard))
    )
      throw Error("Invalid custody or signing domain");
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
    const ip = position
      ? c.getV03IsolatedDecoder(this.venue.schema ?? 6).decode(position)
      : null;
    return {
      wallet: wallet ? getTokenDecoder().decode(wallet).amount : 0n,
      margin: margin
        ? c.getV03MarginDecoder(this.venue.schema ?? 6).decode(margin).cash
        : 0n,
      cash: ip?.cash ?? 0n,
      lots: ip?.core.q ?? 0n,
      mark: c.getV03MarketRiskEntryDecoder(this.venue.schema ?? 6).decode(risk)
        .price,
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
    return this.resolve(() =>
      this.chain.send(this.owner, instructions, [], (signature, original) => {
        sessionStorage.setItem(this.pendingKey, JSON.stringify(original));
        onSigned(signature);
      }),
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
        .then((b) => c.getV03IsolatedDecoder(this.venue.schema ?? 6).decode(b)),
      this.chain
        .read(m.risk)
        .then((b) =>
          c.getV03MarketRiskEntryDecoder(this.venue.schema ?? 6).decode(b),
        ),
      this.chain
        .read(a.margin)
        .then((b) => c.getV03MarginDecoder(this.venue.schema ?? 6).decode(b)),
      this.chain.read(m.layout).then((b) => c.getRiskLayoutDecoder().decode(b)),
    ]);
    const release = amount > margin.cash ? amount - margin.cash : 0n;
    const instructions: Instruction[] = [];
    if (release) {
      const leg = position.core,
        scale = c.v03QuoteUnits(this.venue.schema ?? 6).perAtom;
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
        this.venue.schema ?? 6,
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
    policy: keyof typeof c.executionPolicyLabel = "best",
    signedGross = allIn,
    review?: (lines: string[]) => Promise<boolean>,
  ) {
    if (quantity <= 0n || allIn < 0n || maxFee < 0n)
      throw Error("Invalid signed order limits");
    const a = await this.accounts(m);
    const schema = this.venue.schema ?? 6;
    if (schema !== 7 && policy !== "best")
      throw Error("Execution policy requires the unified deployment");
    const universe = schema===7 ? await c.discoverMarketLanes(this.chain.rpc,a.domain,m.id) : {slot:0n,nominees:m.nominees};
    const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
    const clock = address("SysvarC1ock11111111111111111111111111111111");
    const firms =
      policy === "bestOfMenu"
        ? await Promise.all(
            universe.nominees.map((n) => c.firmPublicationAddress(n.lane)),
          )
        : [];
    const keys = [
      ...new Set([
        a.margin,
        a.position,
        a.record,
        m.layout,
        m.risk,
        m.market,
        m.budget,
        this.venue.signing,
        clock,
        ...universe.nominees.flatMap((n) => [
          n.registration,
          n.lane,
          n.book,
          n.price,
          n.position,
          n.record,
        ]),
        ...firms,
      ]),
    ];
    const bank = await c.readCoherentAccounts(
      this.chain.rpc,
      keys,
      "confirmed",
      universe.slot,
    );
    const accounts = new Map(keys.map((key, i) => [key, bank.value[i]]));
    const bytes = (key: Address, owner: Address = program) => {
      const entry = accounts.get(key);
      if (
        !entry ||
        entry.owner !== owner ||
        entry.executable ||
        entry.data[1] !== "base64"
      )
        throw Error("Invalid preview account " + key);
      return c.fromBase64(entry.data[0]);
    };
    const clockData = bytes(
      clock,
      address("Sysvar1111111111111111111111111111111111111"),
    );
    const clockView = new DataView(
      clockData.buffer,
      clockData.byteOffset,
      clockData.byteLength,
    );
    const slot = clockView.getBigUint64(0, true),
      now = clockView.getBigInt64(32, true);
    const margin = c.getV03MarginDecoder(schema).decode(bytes(a.margin));
    const trader = c.getV03IsolatedDecoder(schema).decode(bytes(a.position));
    const record = c.getExecutionRecordDecoder().decode(bytes(a.record));
    const layout = c.getRiskLayoutDecoder().decode(bytes(m.layout));
    const risk = c.getV03MarketRiskEntryDecoder(schema).decode(bytes(m.risk));
    const binding = c
      .getOrderSigningDomainDecoder()
      .decode(bytes(this.venue.signing));
    const market = c.getMarketDecoder().decode(bytes(m.market));
    const budget = c.getExposureBudgetDecoder().decode(bytes(m.budget));
    if (
      market.id !== m.id ||
      market.domain !== a.domain ||
      budget.market !== m.market ||
      risk.market !== m.market ||
      binding.domain !== a.domain ||
      binding.version !== schema ||
      record.financial !== a.position
    )
      throw Error("Invalid financial snapshot identity");
    const admission = (ip: typeof trader, baseLimit: bigint, stress = 0, reduceOnly = false) =>
      c.prepareUnifiedAdmission(
        {
          cash: ip.cash,
          fraction: "fundedRemainder" in ip ? ip.fundedRemainder : 0n,
          reserved: ip.core.reservations,
          baseLimit,
          reduceOnly,
          rows: [
            {
              ...ip.core,
              market: m.id,
              mark: risk.price * 1_000_000n,
              index: risk.fundingIndex,
              maintenanceBps: market.maintenanceBps,
              initialBps: market.initialBps,
              restricted: risk.settlementStatus !== 0,
            },
          ],
        },
        m.id,
        stress,
      );
    const live = (publishedSlot: bigint, publishedTime: bigint, ttl: number) =>
      publishedSlot <= slot &&
      slot - publishedSlot <= BigInt(Math.min(ttl, 800)) &&
      publishedTime >= 0n &&
      publishedTime <= now &&
      now - publishedTime <= 120n;
    const quotes = await Promise.all(
      universe.nominees.map(async (n, i) => {
        const registration = c
          .getMakerRegistrationDecoder()
          .decode(bytes(n.registration));
        const lane = c.getMakerLaneDecoder().decode(bytes(n.lane));
        const book = c.maker.getBookDecoder().decode(bytes(n.book, n.producer));
        const price = c.maker
          .getPriceDecoder()
          .decode(bytes(n.price, n.producer));
        const ip = c.getV03IsolatedDecoder(schema).decode(bytes(n.position));
        const execution = c.getExecutionRecordDecoder().decode(bytes(n.record));
        const firmKey = firms[i];
        const firmBytes =
          firmKey && accounts.get(firmKey) ? bytes(firmKey) : undefined;
        const firm = firmBytes
          ? getBindingPublicationDecoder().decode(firmBytes)
          : undefined;
        if (
          firm &&
          (!BINDING_PUBLICATION_DISCRIMINATOR.every(
            (v, j) => v === firm.discriminator[j],
          ) ||
            firm.version !== schema ||
            firm.lane !== n.lane ||
            firm.owner !== registration.owner)
        )
          throw Error("Invalid firm publication");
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
        const consumed = buy ? lane.consumedAsk : lane.consumedBid;
        const terms = firm?.terms ?? shape;
        const levels = buy ? terms.asks : terms.bids;
        const ends = levels.map((r) =>
          "endLots" in r ? r.endLots : BigInt(r.end),
        );
        const limit = lane.baseLimit - lane.reservedBase;
        const cap = buy ? limit + ip.core.q : limit - ip.core.q;
        const headroom = buy
          ? terms.shortCap + ip.core.q
          : terms.longCap - ip.core.q;
        const depth = (ends.at(-1) ?? 0n) - consumed;
        const size = [quantity, depth, cap, headroom].reduce((v, w) =>
          v < w ? v : w,
        );
        const current =
          registration.active === 1 &&
          lane.active === 1 &&
          ip.closed === 0 &&
          (firm
            ? firm.active &&
              firm.depthEpoch === lane.depthEpoch &&
              now < firm.expiryTime &&
              slot < firm.expirySlot &&
              live(firm.slot, firm.time, terms.ttlSlots)
            : shape.mode !== 0 &&
              price.sequence > 0n &&
              price.structuralEpoch === book.structuralEpoch &&
              live(price.slot, price.time, terms.ttlSlots));
        const check = admission(ip, limit, budget.makerStressBps);
        const quote = (lots: bigint) => {
          if (
            !current ||
            lots <= 0n ||
            lots > size ||
            (!firm && shape.mode === 3 && lots > (buy ? ip.core.q : -ip.core.q))
          )
            return null;
          if (firm) return c.bindingQuote(firm, buy, ip.core.q, consumed, lots);
          try {
            return quoteCanonical(
              shape,
              price.anchor,
              buy ? 0 : 1,
              lots,
              ip.core.q,
              consumed,
              800,
            ).gross;
          } catch {
            return null;
          }
        };
        const anchor = firm?.anchor ?? price.anchor;
        const offset = firm
          ? (buy ? firm.terms.asks : firm.terms.bids).reduce(
              (out, r, j, rows) => {
                const start = j === 0 ? 0 : rows[j - 1].end;
                return (
                  BigInt(r.offset) + BigInt(r.slope) * BigInt(r.end - start - 1)
                );
              },
              0n,
            )
          : 0n;
        return {
          n: firm ? { ...n, firmPublication: firmKey } : n,
          ip,
          execution,
          anchor,
          priceLow: !buy && firm ? anchor - offset : anchor,
          priceHigh: buy && firm ? anchor + offset : anchor,
          generation: firm?.generation ?? 0n,
          id: n.id,
          quantity: size,
          gross: quote(size) ?? 0n,
          minimum: 1n,
          maximum: size > 0n ? size : 0n,
          quantityHints: ends.map((e) => e - consumed),
          executableGross: (lots: bigint) => {
            const value = quote(lots);
            return value !== null && check(buy ? -lots : lots, value, 0n)
              ? value
              : null;
          },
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
    const delta = buy ? quantity : -quantity;
    const traderCheck = admission(trader, 100_000_000n, 0, margin.liquidationSession !== 0n);
    const preview =
      schema === 7
        ? c.discoverUnified({
            quantity,
            buy,
            maxFee,
            allInLimit: allIn,
            grossLimit: policy === "bestOfMenu" ? signedGross : undefined,
            makers: quotes,
            admitsTrader: (gross, fee) => traderCheck(delta, gross, fee),
          })
        : undefined;
    const ids = preview
      ? policy === "explicit"
        ? (preview.best?.legs.map((l) => l.id) ?? [])
        : preview.nominees
      : c.shortlistV03(
          quotes.filter((q) => q.gross > 0n),
          buy,
          quantity,
        );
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
      // Canonical demo books have zero spread and skew. Include every current firm marginal price.
      price: [
        selected.reduce(
          (n, q) => (n < q.priceLow ? n : q.priceLow),
          selected[0].priceLow,
        ) * 1_000_000n,
        selected.reduce(
          (n, q) => (n > q.priceHigh ? n : q.priceHigh),
          selected[0].priceHigh,
        ) * 1_000_000n,
      ],
    });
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
      this.venue.schema ?? 6,
    );
    if (plan.kind !== "prepared")
      throw Error("Order requires a narrower page range");

    const args = {
      ...m,
      ...a,
      signer: this.owner,
      signing: this.venue.signing,
      intent: {
        schema: this.venue.schema ?? 6,
        signatureVersion: this.venue.schema ?? 6,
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
        candidates: selected.map((q) => ({
          ...q.candidate,
          exactLots:
            policy === "explicit"
              ? preview!.best!.legs.find((l) => l.id === q.id)!.lots
              : 0n,
        })),
      },
    };
    const coverage = {
      traderPosition: a.position,
      nominees: selected.map((q) => q.n),
      pages: plan.pages,
    };
    const ix =
      this.venue.schema === 7
        ? await c.buildUnifiedMarketOrder(
            policy === "bestOfMenu"
              ? {
                  kind: policy,
                  grossLimit: signedGross,
                  generations: selected.map((q) => q.generation),
                  vectors: preview!.menu,
                }
              : { kind: policy },
            args,
            coverage,
          )
        : await c.buildV03MarketOrder("best", args, coverage);
    if (schema === 7 && review) {
      const lines = [
        c.executionPolicyLabel[policy],
        (buy ? "Buy " : "Sell ") + quantity + " lots of " + m.symbol,
        "Signed all-in " +
          (buy ? "maximum " : "minimum ") +
          allIn +
          " atoms. Fee ceiling " +
          maxFee +
          " atoms.",
        "Nominees " +
          selected
            .map(
              (q) =>
                q.id +
                " (authority " +
                q.candidate.authorityEpoch +
                ", shape " +
                q.candidate.shapeEpoch +
                ", depth " +
                q.candidate.depthEpoch +
                ", firm " +
                q.generation +
                ")",
            )
            .join(", "),
        "Preview at slot " +
          slot +
          ". Expires at slot " +
          args.intent.expirySlot +
          " or " +
          new Date(Number(args.intent.expiryTime) * 1000).toISOString(),
        "Preview all-in " +
          preview!.best!.allIn +
          " atoms. Clearing evaluates current terms at execution.",
      ];
      if (policy === "bestOfMenu")
        lines.push(
          "Signed gross " +
            (buy ? "maximum " : "minimum ") +
            signedGross +
            " atoms.",
          "Permitted lot vectors " +
            preview!.menu
              .map((v) => "[" + v.slice(0, selected.length).join(", ") + "]")
              .join(" "),
        );
      if (policy === "explicit")
        lines.push(
          "Exact lots " +
            args.intent.candidates.map((c) => c.exactLots).join(", "),
        );
      if (!(await review(lines))) throw Error("Order cancelled before signing");
    }
    return this.submit([ix], onSigned);
  }
}
