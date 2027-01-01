import CancelWalkResult

namespace Program.CancelWalkSetup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}
open CancelWalkFrame (Effect State)

open CancelWalkPrefix (Built Initial)
open PlacementCrossSetup (Inputs)
open PlaceIndex (count)
open CancelKeeperGate (live)
open CancelKeeperWalk (cross)
open CancelWalkResult (run)
variable {domain pid first size clock total : Ptr}

def allocated (s : SvmState) (b : Book) := {s with stackSp := b.ctx}

structure Input (s : SvmState) (b : Book) (domain pid first size clock : Ptr) : Prop where
  ctx : b.ctx = s.stackSp-256
  space : 4328 ≤ s.stackSp.toNat
  cap : count b.m ≤ 16
  setup : Inputs (allocated s b) b domain pid first size clock
  service : ∀ base, PlacementMarkets.setup b.ctx domain pid first size clock (allocated s b) =
      .ok () base → ∀ i < count b.m, ∀ cash t, Built b base cash i t → Mapped b t i

theorem top (h : Input s b domain pid first size clock) :
    b.ctx.toNat+256 = s.stackSp.toNat := by
  have := h.space
  rw [h.ctx,u64_sub_toNat_noWrap (by change 256 ≤ s.stackSp.toNat;omega),
    show (256:Ptr).toNat = 256 by rfl];omega

def scan (b : Book) (size total : Ptr) :=
  run b.ctx b.p (word b.m 83) (UInt64.ofNat (count b.m)) total size

theorem setup (h : Input s b domain pid first size clock) (total : Ptr) :
    ∃ base, Initial b base (count b.m) ∧ GovernInput.Frame s base 256 ∧
      cross domain pid first size clock b.p total s =
        if live b.m then scan b size total base else .err 6001 s := by
  obtain ⟨base,setup,site,zero,sp,quiet,mem⟩ := PlacementCrossSetup.run h.setup
  have width := top h
  have space := h.space
  have limit := h.cap
  have low : base.stackSp = b.ctx := sp
  have init : Initial b base (count b.m) := ⟨site,zero,h.cap,h.setup.high,
    by rw [low];omega,h.service base setup⟩
  have fr : GovernInput.Frame s base 256 :=
    ⟨by rw [low,width],fun j ge => mem j (.inr (by omega)),quiet⟩
  have im : BytesAt s b.p b.m.data := FundEvent.move h.setup.margin (fun _ _ _ => rfl)
  have firstStep : stackAlloc 256 s = .ok b.ctx (allocated s b) := by
    unfold allocated;rw [h.ctx];rfl
  have sizeEq : (base.readU32 (b.p+150)).toUInt64 = UInt64.ofNat (count b.m) := by
    rw [← PlaceVector.countAt site.margin site.size,UInt64.ofNat_toNat]
  have cashEq : base.readU64 (b.p+83) = word b.m 83 :=
    OwnerRead.wordAt site.margin 83 (by have := site.size;omega)
  refine ⟨base,init,fr,?_⟩
  have session := CancelKeeperGate.checkedSession im h.setup.size h.cap
  rw [cross]
  by_cases active : live b.m
  · rw [ite_eq_left active] at session
    rw [ite_eq_left active,bind session,
      bind firstStep,bind setup,bind (RouteRule.intLoad ..),bind (RouteRule.wordLoad ..),
      sizeEq,cashEq,scan,CancelWalkResult.split]
  · rw [ite_eq_right active] at session
    rw [ite_eq_right active,refused session]

end Program.CancelWalkSetup
