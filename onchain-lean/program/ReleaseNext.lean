import ReleaseDispatch

namespace Program.ReleaseNext
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}

def loc (w : Book) (left width : Ptr) :=
  Venue.Tick.atTick (w.plan left).y width.toNat

def onPage (w : Book) := TickMemberRead.orders w.p = false ∧ w.x.leg.q ≠ 0

def build (b : Slots) (ctx left width : Ptr) :=
  TickAfter.make ctx (AccountView.dataPtr b.pos) left width

structure Visit (t : SvmState) (b : Slots) (ctx left width : Ptr) (w : Book) : Prop where
  page : ∃ k raw used,
    TickVisit.Inputs t ctx (AccountView.dataPtr b.record) (ctx+328)
      w.e w.record w.layout (loc w left width) w.xs used k ∧
    RiskWire.lookup w.xs k = some raw ∧ raw.data.length = 4393 ∧
    (∀ acc, GovernInput.Image (CollectTable.input t) acc raw → acc.toNat+4481 < 2^64) ∧
    TickHeader.accepts w.e raw w.layout (read w.record.data 79 2) (loc w left width)

structure Input (u : SvmState) (b : Slots) (ctx width : Ptr) (w : Book) : Prop where
  data : TickAfter.Inputs u ctx (AccountView.dataPtr b.record) (AccountView.dataPtr b.pos)
    (AccountView.dataPtr b.layout) width w.p w.x
  record : BytesAt u (AccountView.dataPtr b.record) w.record.data
  size : w.record.data.length = 124
  value : width.toNat = read w.layout.data 46 8

structure Destination (u : SvmState) (b : Slots) (ctx left width : Ptr) (w : Book) : Prop where
  signed : onPage w → TickLocate.valid (loc w left width)
  lookup : onPage w → ∀ t, build b ctx left width u = .ok () t → Visit t b ctx left width w

theorem fraction (h : Resolved w) : (word w.p 149).toNat = read w.p.data 149 8 := by
  have lt := h.fraction
  exact Nat.mod_eq_of_lt (by omega : read w.p.data 149 8 < 2^64)

theorem cash (h : Resolved w) (pay : w.amount n left right) :
    TickMemberFunds.allowed left (word w.p 149) := by
  have lim := h.limit
  have split := Venue.Release.releaseFunded pay
  have increase : right.toNat = (word w.m 83).toNat+n.toNat := split.2.2.1
  have total := split.2.2.2.1
  have paid : 0 ≤ (credit w.x).atoms := Int.natCast_nonneg _
  change (left.toNat : Int) + right.toNat + (credit w.x).atoms = _ at total
  have le : left.toNat ≤ (word w.p 45).toNat := by omega
  rw [TickMemberFunds.allowed,TickMemberFunds.funds,fraction h]
  exact ⟨h.fraction,Nat.le_trans (Nat.add_le_add_right (Nat.mul_le_mul_right (10^12) le) _) lim⟩

theorem created (h : Resolved w) (data : Input u b ctx width w) (pay : w.amount n left right)
    (dst : Destination u b ctx left width w) :
    ∃ t, build b ctx left width u = .ok () t := by
  have d := data.data
  have mem := TickMemberRead.updated d.pos d.widthOk d.prepared
  apply (TickMemberImage.decision mem left).2.2.2.mpr
  refine ⟨cash h pay,?_⟩
  by_cases off : TickMemberRead.orders w.p = true
  · exact .inl off
  by_cases flat : w.x.leg.q = 0
  · exact .inr (.inl flat)
  refine .inr (.inr ?_)
  rw [TickMemberWeight.member,fraction h]
  exact dst.signed ⟨Bool.eq_false_iff.mpr off,flat⟩

theorem constructed (data : Input u b ctx width w) (op : build b ctx left width u = .ok () t) :
    traceOf t = traceOf u ∧ ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → t.mem j = u.mem j := by
  have d := data.data
  have mem := TickMemberRead.updated d.pos d.widthOk d.prepared
  obtain ⟨_,k,fr⟩ := TickMemberTag.classification ((TickMemberImage.decision mem left).2.2.1 t op)
  have low := d.pos.above
  have high := d.pos.below
  have hi := (AccountView.dataPtr b.pos).toNat_lt
  have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  exact ⟨fr.quiet,fun j ge => fr.keep j (by omega) (.inr (by omega))⟩

end Program.ReleaseNext
