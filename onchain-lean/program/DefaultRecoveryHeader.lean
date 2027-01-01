import DefaultRecoveryWire
import AdlPermitHeader
import AdlPermitFields

namespace Program.DefaultRecoveryHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open MarketReservesHeader (marker)
open CollectSequence (bind)
open DefaultRecoveryWire (ptrs)
open AdlPermitHeader (view flag)
abbrev Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) :=
  AdlPermitHeader.Images s (ptrs q) rt (common b)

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
  s.mem q.r = ABI.nonDupMarker

theorem publicPart (im : Images s q rt b) :
    DefaultRecovery.publicRows q.g q.d q.m q.st q.role q.risk q.pid s = .ok () t ↔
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
      AccountImage.asByte im.risk.data 242 (by change 242 < b.risk.raw.data.length;omega)
    rw [flag,bind (RouteRule.byteLoad ..),Owner.check,require_ok_iff,decide_eq_true_eq]
    change s.mem _ ≤ _ ∧ _ ↔ _
    rw [eq]
  change (do
    requireSigner q.g
    MarketReserves.record q.d q.pid 82 0x1b7329923fe7bfa7
    MarketReserves.record q.m q.pid 83 0x9ac6e30037d5bedb
    MarketReserves.record q.st q.pid 51 0xc2a4605fd77b7d00
    MarketReserves.record q.role q.pid 88 0x9afdf9e918c5db2e
    MarketReserves.record q.risk q.pid 243 0x0daa795200b17e82
    flag q.risk
    requireWritable q.risk 2000 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨sig,rfl⟩,_,od,_,om,_,ost,_,oro,_,ork,_,test,wr,rfl⟩
    obtain ⟨d,rfl⟩ := (dRow _).mp od
    obtain ⟨m,rfl⟩ := (mRow _).mp om
    obtain ⟨st,rfl⟩ := (stRow _).mp ost
    obtain ⟨role,rfl⟩ := (roleRow _).mp oro
    obtain ⟨risk,rfl⟩ := (riskRow _).mp ork
    obtain ⟨f,rfl⟩ := (check risk.2.2.1 _).mp test
    exact ⟨⟨im.g.signer.mp sig,d,m,st,role,risk,f,im.risk.writable.mp wr⟩,rfl⟩
  · rintro ⟨⟨sig,d,m,st,role,risk,f,wr⟩,rfl⟩
    exact ⟨_,⟨im.g.signer.mpr sig,rfl⟩,
      _,(dRow _).mpr ⟨d,rfl⟩,
      _,(mRow _).mpr ⟨m,rfl⟩,
      _,(stRow _).mpr ⟨st,rfl⟩,
      _,(roleRow _).mpr ⟨role,rfl⟩,
      _,(riskRow _).mpr ⟨risk,rfl⟩,
      _,(check risk.2.2.1 _).mpr ⟨f,rfl⟩,im.risk.writable.mpr wr,rfl⟩

theorem width (h : header rt b) : AdlPermitFields.Width (common b) := by
  obtain ⟨⟨_,d,m,st,role,risk,_,_⟩,⟨e,ma,_,ip,l,r⟩⟩ := h
  exact ⟨d.2.2.1,m.2.2.1,st.2.2.1,role.2.2.1,risk.2.2.1,e.2.2.1,ma.2.2.1,
    ip.2.2.1,l.2.2.1,r.2.2.1⟩

theorem data (h : Images s q rt b) : AdlPermitFields.Data s (ptrs q) (common b) :=
  ⟨h.g.info.address,⟨h.d.info.address,h.d.data,Nat.le_trans h.low h.d.high⟩,
    ⟨h.m.info.address,h.m.data,Nat.le_trans h.low h.m.high⟩,
    ⟨h.st.info.address,h.st.data,Nat.le_trans h.low h.st.high⟩,
    ⟨h.role.info.address,h.role.data,Nat.le_trans h.low h.role.high⟩,
    ⟨h.risk.info.address,h.risk.data,Nat.le_trans h.low h.risk.high⟩,
    ⟨h.e.info.address,h.e.data,Nat.le_trans h.low h.e.high⟩,
    ⟨h.ma.info.address,h.ma.data,Nat.le_trans h.low h.ma.high⟩,
    ⟨h.ip.info.address,h.ip.data,Nat.le_trans h.low h.ip.high⟩,
    ⟨h.l.info.address,h.l.data,Nat.le_trans h.low h.l.high⟩,
    ⟨h.r.info.address,h.r.data,Nat.le_trans h.low h.r.high⟩⟩

end Program.DefaultRecoveryHeader
