import MarketReservesWire
import FeeOpenHeader

namespace Program.MarketReservesHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesWire (Slots check)
open MarketReservesRule (Bundle header)
open BankSlot (Slot)
open OrderRule (Row)
variable {s t u : SvmState} {p pid n tag : Ptr} {rt : StartRule.Runtime} {q : Slots}
    {b : Bundle} {r : Row}

structure Images (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  g : Slot s q.g b.g.raw b.g.funds
  cfg : Slot s q.cfg b.cfg.raw b.cfg.funds
  domain : Slot s q.domain b.domain.raw b.domain.funds
  market : Slot s q.market b.market.raw b.market.funds
  mint : Slot s q.mint b.mint.raw b.mint.funds
  vault : Slot s q.vault b.vault.raw b.vault.funds
  ins : Slot s q.ins b.ins.raw b.ins.funds
  fees : Slot s q.fees b.fees.raw b.fees.funds
  pool : Slot s q.pool b.pool.raw b.pool.funds
  token : Slot s q.token b.token.raw b.token.funds
  sys : Slot s q.sys b.sys.raw b.sys.funds
  auth : Address.Stored s (AccountView.keyPtr (MarketReservesWire.resolve s q)) b.auth.raw.account.key
  marker : s.mem q.auth ≠ 0

abbrev Original (s : SvmState) (q : Slots) :=
  s.mem q.cfg = ABI.nonDupMarker ∧
  s.mem q.domain = ABI.nonDupMarker ∧
  s.mem q.market = ABI.nonDupMarker ∧
  s.mem q.mint = ABI.nonDupMarker ∧
  s.mem q.auth ≠ 0 ∧
  s.mem q.vault = ABI.nonDupMarker ∧
  s.mem q.ins = ABI.nonDupMarker ∧
  s.mem q.fees = ABI.nonDupMarker ∧
  s.mem q.pool = ABI.nonDupMarker ∧
  s.mem q.token = ABI.nonDupMarker ∧
  s.mem q.sys = ABI.nonDupMarker

theorem marker (ok : MarketReserves.record p pid n tag s = .ok () t) :
    s.mem p = ABI.nonDupMarker ∧ t = s := by
  simp [MarketReserves.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,Owner.check,AccountView.lamports,
    require_ok_iff,and_assoc] at ok
  exact ⟨ok.1,ok.2.2.2.2.2.2⟩

theorem record (im : MakerHeader.Image s p r.raw) (balance : s.readU64 (p+ABI.accLamportsOffset) = r.funds)
    (id : Address.Stored s pid rt.env.program) (min : 8 ≤ n.toNat) (t : SvmState) :
    MarketReserves.record p pid n tag s = .ok () t ↔
    MarketReservesRule.typed rt r n.toNat (encode 8 tag.toNat) ∧ t = s := by
  have width (x : Ptr) (large : n ≤ x) : 8 ≤ x :=
    UInt64.le_trans (UInt64.le_iff_toNat_le.mpr min) large
  have same : MarketReserves.record p pid n tag s = .ok () t ↔
      r.funds ≠ 0 ∧ MakerPublish.record p pid n tag s = .ok () t := by
    simp [MarketReserves.record,MakerPublish.record,bind_ok_iff,OwnerContext.one,
      requireNonDup_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,
      AccountView.lamports,Owner.check,require_ok_iff,balance,and_assoc]
    grind
  rw [same,MakerHeader.record im id min t,MarketReservesRule.typed,MakerHeader.Valid]
  simp only [and_assoc]

theorem token (im : Slot s p r.raw r.funds) :
    MarketReserves.tokenCheck p s = .ok () t ↔
      r.raw.account.key = CreateDomainToken.classic ∧ r.raw.executable = true ∧ t = s := by
  have same : MarketReserves.tokenCheck p s = .ok () t ↔
      (do CPI.checkTokenProg p;Owner.check (← AccountView.isExecutable p) : SolanaM Unit) s =
        .ok () t := by
    simp only [MarketReserves.tokenCheck,CPI.checkTokenProg,GovernRole.assoc,
      bind_ok_iff,OwnerContext.one,require_ok_iff]
  rw [same,bind_ok_iff,OwnerContext.one]
  simp [CreateDomainToken.token im.info.address.bytes.data,AccountView.isExecutable,Owner.check,
    bind_ok_iff,require_ok_iff,and_assoc]
  intro _
  exact fun _ => im.executable

theorem sys (im : Slot s p r.raw r.funds) :
    PrefundFee.system p s = .ok () t ↔
      r.raw.account.key = 0 ∧ r.raw.executable = true ∧ t = s := by
  have eq : PrefundFee.system p s = .ok () t ↔
      (do CPI.checkSystemProg p;Owner.check (← AccountView.isExecutable p) : SolanaM Unit) s =
        .ok () t := by
    simp only [PrefundFee.system,CPI.checkSystemProg,GovernRole.assoc,
      bind_ok_iff,OwnerContext.one,require_ok_iff]
  rw [eq,bind_ok_iff,OwnerContext.one]
  simp [CreateFresh.system im.info.address.bytes.data,AccountView.isExecutable,Owner.check,
    bind_ok_iff,require_ok_iff,and_assoc]
  intro _
  exact fun _ => im.executable

theorem typed (im : Images s q rt b) :
    MarketReserves.typed q.g q.cfg q.domain q.market q.pid s = .ok () t ↔
      b.g.raw.signer = true ∧ b.g.raw.account.writable = true ∧
      MarketReservesRule.typed rt b.cfg 42 [45,39,101,43,115,72,131,40] ∧
      MarketReservesRule.typed rt b.domain 82 [167,191,231,63,146,41,115,27] ∧
      MarketReservesRule.typed rt b.market 83 [219,190,213,55,0,227,198,154] ∧ t = s := by
  have view {a : Ptr} {raw : Raw} {v : Ptr} (f : Slot s a raw v) :
      MakerHeader.Image s a raw :=
    ⟨f.info,Nat.le_trans im.low f.high,f.data,by have := f.data.1;have := f.high;have : 0 < ACC_MEM_LO.toNat := (by decide);omega⟩
  have cfg := record (r := b.cfg) (n := 42) (tag := 0x288348732b65272d)
    (view im.cfg) im.cfg.balance im.program (by decide)
  have dom := record (r := b.domain) (n := 82) (tag := 0x1b7329923fe7bfa7)
    (view im.domain) im.domain.balance im.program (by decide)
  have mkt := record (r := b.market) (n := 83) (tag := 0x9ac6e30037d5bedb)
    (view im.market) im.market.balance im.program (by decide)
  simp only [MarketReserves.typed,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,im.g.signer]
  constructor
  · rintro ⟨_,⟨sign,rfl⟩,_,⟨w,rfl⟩,v,c,u,d,m⟩
    obtain ⟨c',rfl⟩ := (cfg _).mp c
    obtain ⟨d',rfl⟩ := (dom _).mp d
    exact ⟨sign,im.g.writable.mp w,c',d',(mkt _).mp m⟩
  · rintro ⟨sign,w,c,d,m,rfl⟩
    exact ⟨_,⟨sign,rfl⟩,_,⟨im.g.writable.mpr w,rfl⟩,_,(cfg _).mpr ⟨c,rfl⟩,_,(dom _).mpr ⟨d,rfl⟩,
      (mkt _).mpr ⟨m,rfl⟩⟩

end Program.MarketReservesHeader
