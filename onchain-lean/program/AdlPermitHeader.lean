import AdlPermitWire
import MarketReservesHeader

namespace Program.AdlPermitHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open MarketReservesHeader (marker)
open CollectSequence (bind)
structure Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  g : Slot s q.g b.g.raw b.g.funds
  d : Slot s q.d b.d.raw b.d.funds
  m : Slot s q.m b.m.raw b.m.funds
  st : Slot s q.st b.st.raw b.st.funds
  role : Slot s q.role b.role.raw b.role.funds
  risk : Slot s q.risk b.risk.raw b.risk.funds
  e : Slot s q.e b.e.raw b.e.funds
  ma : Slot s q.ma b.ma.raw b.ma.funds
  ip : Slot s q.ip b.ip.raw b.ip.funds
  l : Slot s q.l b.l.raw b.l.funds
  r : Slot s q.r b.r.raw b.r.funds
  dst : Slot s q.dst b.dst.raw b.dst.funds
  sys : Slot s q.sys b.sys.raw b.sys.funds

abbrev Original (s : SvmState) (q : Slots) :=
  s.mem q.d = ABI.nonDupMarker ∧
  s.mem q.m = ABI.nonDupMarker ∧
  s.mem q.st = ABI.nonDupMarker ∧
  s.mem q.role = ABI.nonDupMarker ∧
  s.mem q.risk = ABI.nonDupMarker ∧
  s.mem q.e = ABI.nonDupMarker ∧
  s.mem q.ma = ABI.nonDupMarker ∧
  s.mem q.ip = ABI.nonDupMarker ∧
  s.mem q.l = ABI.nonDupMarker ∧
  s.mem q.r = ABI.nonDupMarker ∧
  s.mem q.dst = ABI.nonDupMarker ∧
  s.mem q.sys = ABI.nonDupMarker

theorem view {a : Ptr} {r : Raw} {v : Ptr} (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (f : Slot s a r v) : MakerHeader.Image s a r :=
  ⟨f.info,Nat.le_trans low f.high,f.data,
    by have := f.data.1;have := f.high;have : 0 < ACC_MEM_LO.toNat := (by decide);omega⟩

def flag (risk : Ptr) : SolanaM Unit := do
  Owner.check ((← loadU8 (dataPtr risk) 242) <= 1)

def vector (ma : Ptr) : SolanaM Unit := do
  Owner.check (162 + (← loadU32 (dataPtr ma) 150).toUInt64 * 96 <= (← AccountView.dataLen ma))

theorem count (h : Slot s p b.ma.raw b.ma.funds) (width : 162 ≤ b.ma.raw.data.length) :
    vector p s = .ok () t ↔
    162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧ t = s := by
  have lt : b.ma.raw.data.length < 2^64 := by
    have := h.data.fits
    have := h.high
    have : 0 < ACC_MEM_LO.toNat := by decide
    omega
  have size := OwnerAdmission.readLength h.info (UInt64.ofNat b.ma.raw.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt])
  have read : (s.readU32 (dataPtr p+150)).toNat = Wire.read b.ma.raw.data 150 4 :=
    read32 h.data 150 (by omega)
  have small := (s.readU32 (dataPtr p+150)).toNat_lt
  rw [vector,bind (RouteRule.intLoad ..)]
  simp only [AccountView.dataLen,rawLoadU64,Bind.bind,SolanaM.bind,Owner.check,size,require_ok_iff,
    decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,UInt32.toNat_toUInt64,
    UInt64.toNat_ofNat',show (162:Ptr).toNat = 162 by rfl,show (96:Ptr).toNat = 96 by rfl,
    Nat.mod_eq_of_lt lt,Nat.mod_eq_of_lt (by omega :
      Wire.read b.ma.raw.data 150 4 * 96 < 2^64),
    Nat.mod_eq_of_lt (by omega : 162 + Wire.read b.ma.raw.data 150 4 * 96 < 2^64),read]

theorem publicPart (im : Images s q rt b) :
    AdlPermitAccounts.publicRows q.g q.d q.m q.st q.role q.risk q.pid s = .ok () t ↔
    publicRows rt b ∧ t = s := by
  have dRow := MarketReservesHeader.record (r:=b.d) (n:=82) (tag:=0x1b7329923fe7bfa7)
    (view im.low im.d) im.d.balance im.program (by decide)
  have mRow := MarketReservesHeader.record (r:=b.m) (n:=83) (tag:=0x9ac6e30037d5bedb)
    (view im.low im.m) im.m.balance im.program (by decide)
  have stRow := MarketReservesHeader.record (r:=b.st) (n:=51) (tag:=0xc2a4605fd77b7d00)
    (view im.low im.st) im.st.balance im.program (by decide)
  have roleRow := MarketReservesHeader.record (r:=b.role) (n:=88) (tag:=0x9afdf9e918c5db2e)
    (view im.low im.role) im.role.balance im.program (by decide)
  have riskRow := MarketReservesHeader.record (r:=b.risk) (n:=243) (tag:=0x0daa795200b17e82)
    (view im.low im.risk) im.risk.balance im.program (by decide)
  have check (width : 243 ≤ b.risk.raw.data.length) (w : SvmState) :
      flag q.risk s = .ok () w ↔ byte b.risk.raw 242 ≤ 1 ∧ w = s := by
    have eq : s.mem (dataPtr q.risk+242) = byte b.risk.raw 242 :=
      AccountImage.asByte im.risk.data 242 (by omega)
    rw [flag,bind (RouteRule.byteLoad ..),Owner.check,require_ok_iff,decide_eq_true_eq]
    change s.mem _ ≤ _ ∧ _ ↔ _
    rw [eq]
  change (do
    requireSigner q.g
    requireWritable q.g Err.missingRequiredSignature
    MarketReserves.record q.d q.pid 82 0x1b7329923fe7bfa7
    MarketReserves.record q.m q.pid 83 0x9ac6e30037d5bedb
    MarketReserves.record q.st q.pid 51 0xc2a4605fd77b7d00
    MarketReserves.record q.role q.pid 88 0x9afdf9e918c5db2e
    MarketReserves.record q.risk q.pid 243 0x0daa795200b17e82
    flag q.risk : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff,im.g.signer]
  constructor
  · rintro ⟨_,⟨sig,rfl⟩,_,⟨w,rfl⟩,_,od,_,om,_,ost,_,oro,_,ork,test⟩
    obtain ⟨d,rfl⟩ := (dRow _).mp od
    obtain ⟨m,rfl⟩ := (mRow _).mp om
    obtain ⟨st,rfl⟩ := (stRow _).mp ost
    obtain ⟨role,rfl⟩ := (roleRow _).mp oro
    obtain ⟨risk,rfl⟩ := (riskRow _).mp ork
    obtain ⟨f,rfl⟩ := (check risk.2.2.1 _).mp test
    exact ⟨⟨sig,im.g.writable.mp w,d,m,st,role,risk,f⟩,rfl⟩
  · rintro ⟨⟨sig,w,d,m,st,role,risk,f⟩,rfl⟩
    exact ⟨_,⟨sig,rfl⟩,_,⟨im.g.writable.mpr w,rfl⟩,
      _,(dRow _).mpr ⟨d,rfl⟩,
      _,(mRow _).mpr ⟨m,rfl⟩,
      _,(stRow _).mpr ⟨st,rfl⟩,
      _,(roleRow _).mpr ⟨role,rfl⟩,
      _,(riskRow _).mpr ⟨risk,rfl⟩,
      (check risk.2.2.1 _).mpr ⟨f,rfl⟩⟩

theorem privatePart (im : Images s q rt b) :
    AdlPermitAccounts.privateRows q.e q.ma q.ip q.l q.r q.pid s = .ok () t ↔
      privateRows rt b ∧ t = s := by
  have eRow := MarketReservesHeader.record (r:=b.e) (n:=198) (tag:=0x1a9593cbca88e89e)
    (view im.low im.e) im.e.balance im.program (by decide)
  have maRow := MarketReservesHeader.record (r:=b.ma) (n:=162) (tag:=0x30a1c450c38e1198)
    (view im.low im.ma) im.ma.balance im.program (by decide)
  have ipRow := MarketReservesHeader.record (r:=b.ip) (n:=157) (tag:=0x3e53b672c047a967)
    (view im.low im.ip) im.ip.balance im.program (by decide)
  have lRow := MarketReservesHeader.record (r:=b.l) (n:=64) (tag:=0xd6f0d82b7c842afb)
    (view im.low im.l) im.l.balance im.program (by decide)
  have rRow := MarketReservesHeader.record (r:=b.r) (n:=124) (tag:=0xa82d6fe0ceb6c985)
    (view im.low im.r) im.r.balance im.program (by decide)
  change (do
    MarketReserves.record q.e q.pid 198 0x1a9593cbca88e89e
    MarketReserves.record q.ma q.pid 162 0x30a1c450c38e1198
    vector q.ma
    MarketReserves.record q.ip q.pid 157 0x3e53b672c047a967
    MarketReserves.record q.l q.pid 64 0xd6f0d82b7c842afb
    MarketReserves.record q.r q.pid 124 0xa82d6fe0ceb6c985 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,oe,_,oma,_,vec,_,oip,_,ol,orr⟩
    obtain ⟨e,rfl⟩ := (eRow _).mp oe
    obtain ⟨ma,rfl⟩ := (maRow _).mp oma
    obtain ⟨cap,rfl⟩ := (count (b:=b) im.ma ma.2.2.1).mp vec
    obtain ⟨ip,rfl⟩ := (ipRow _).mp oip
    obtain ⟨l,rfl⟩ := (lRow _).mp ol
    obtain ⟨r,rfl⟩ := (rRow _).mp orr
    exact ⟨⟨e,ma,cap,ip,l,r⟩,rfl⟩
  · rintro ⟨⟨e,ma,cap,ip,l,r⟩,rfl⟩
    exact ⟨_,(eRow _).mpr ⟨e,rfl⟩,_,(maRow _).mpr ⟨ma,rfl⟩,
      _,(count (b:=b) im.ma ma.2.2.1).mpr ⟨cap,rfl⟩,_,(ipRow _).mpr ⟨ip,rfl⟩,
      _,(lRow _).mpr ⟨l,rfl⟩,(rRow _).mpr ⟨r,rfl⟩⟩

end Program.AdlPermitHeader
