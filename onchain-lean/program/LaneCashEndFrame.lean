import LaneCashEndInput

namespace Program.LaneCashEndFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open Governance (Env asBytes)
open CollectPoolLocator (Layout)
open LaneCashOutcome (position record)
open LaneCashEvents (first last)
open LaneEndFrame (preserve)
open LaneCashRevisions (Advanced)
open FundBuffer (Source)
open AccountView (dataPtr keyPtr)
open LaneCashEndInput (Input)
variable {s t z : SvmState} {ctx ip r b j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {k : Key} {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change}
    {ma pos lane : Ptr}

variable (h : Input D z s ctx ma pos lane b r a rows e req plan out)
    (adv : Advanced s t (dataPtr lane) (dataPtr ma) a plan)
include h adv

theorem level : 592 < t.stackSp.toNat ∧ t.stackSp.toNat ≤ z.stackSp.toNat ∧
    t.stackSp.toNat % 8 = 0 := by
  have level := h.paid.level
  have start := h.extra.room
  rw [adv.level,h.paid.align,h.extra.aligned]
  exact ⟨by omega,level.1,rfl⟩

theorem preserve (j : Ptr) (ge : z.stackSp.toNat ≤ j.toNat)
    (off : j.toNat < ctx.toNat+32 ∨ ctx.toNat+472 ≤ j.toNat)
    (low : j.toNat < r.toNat)
    (left : j.toNat < (dataPtr ma).toNat ∨ (dataPtr ma).toNat+1698 ≤ j.toNat)
    (mid : j.toNat < (dataPtr lane).toNat ∨ (dataPtr lane).toNat+191 ≤ j.toNat)
    (right : j.toNat < (dataPtr pos).toNat ∨ (dataPtr pos).toNat+157 ≤ j.toNat) :
    t.mem j = z.mem j :=
  (adv.keep j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans
    (LaneCashEndInput.held h j ge off low left right)

theorem account (ip : Ptr) (xs : Bytes)
    (img : BytesAt z ip xs) (ge : 0x400000000 ≤ ip.toNat)
    (low : ip.toNat+xs.length ≤ r.toNat)
    (left : ip.toNat+xs.length ≤ (dataPtr ma).toNat ∨ (dataPtr ma).toNat+1698 ≤ ip.toNat)
    (mid : ip.toNat+xs.length ≤ (dataPtr lane).toNat ∨ (dataPtr lane).toNat+191 ≤ ip.toNat)
    (right : ip.toNat+xs.length ≤ (dataPtr pos).toNat ∨ (dataPtr pos).toNat+157 ≤ ip.toNat) :
    Source t ip xs := by
  have below := h.orig.below
  have hi := h.orig.bounds.low
  have depth := (level h adv).2.1
  exact ⟨FundEvent.move img (fun j ge lt =>
    preserve h adv j (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)),by omega⟩

theorem images :
    Source t (dataPtr pos) (position a plan).data ∧ Source t r (record a out.location).data := by
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  have below := h.orig.below
  have hi := h.orig.bounds.low
  have depth := (level h adv).2.1
  obtain ⟨_,done⟩ := h.paid.effects
  have keep (j : Ptr) (ge : (dataPtr pos).toNat ≤ j.toNat) : t.mem j = s.mem j :=
    adv.keep j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  exact ⟨⟨FundEvent.move done.positionData (fun j ge _ => keep j ge),by omega⟩,
    ⟨FundEvent.move done.recordData (fun j ge _ => keep j (by omega)),by omega⟩⟩

theorem keys :
    Source t (keyPtr ma) (asBytes a.margin.account.key) ∧
    Source t (keyPtr pos) (asBytes a.position.account.key) ∧
    Source t (keyPtr lane) (asBytes a.lane.account.key) ∧
    Source t b a.budget.data := by
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  have size := h.extra.capacity.size
  refine ⟨account h adv _ _ h.extra.actor base ?_ ?_ ?_ ?_,
    account h adv _ _ h.orig.key ?_ ?_ ?_ ?_ ?_,
    account h adv _ _ h.extra.laneKey ?_ ?_ ?_ ?_ ?_,
    account h adv _ _ h.extra.capacity.image ?_ ?_ ?_ ?_ ?_⟩ <;>
    (try simp only [asBytes,Wire.width]) <;> omega

theorem keySource : LaneCashEventKey.KeySource t ctx a.position.account.key := by
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  have below := h.orig.below
  have hi := h.orig.bounds.low
  have depth := (level h adv).2.1
  have off : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have ptr : t.readU64 (ctx+16) = z.readU64 (ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      preserve h adv j (by omega) (by omega) (by omega) (by omega) (by omega) (by omega))
  exact ⟨by rw [ptr,h.orig.ptr];exact (keys h adv).2.1,by omega,by omega⟩

end Program.LaneCashEndFrame
