import CancelSealSignal

namespace Program.CancelSealWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open BankTable (descriptor)
variable {s v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
variable {z : SvmState} {ctx : Ptr}
open CancelRenewTable (serialized)
variable {used : List Key} {layout : Raw}
open CancelRenewPosted (Posted)
open CancelMovementBranch (target)
open PlacementSite (site shard)
variable {d : SvmState} {g : Nat} {k : Key} {raw : Raw}
open CancelRenewPage (located)
open CancelSealPage (data postedBank)
open CancelSealArrival (Start)
open CancelSealArrival (Movement)
variable {j : Ptr} {ix : Nat}

def writes (s : SvmState) (p i : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) (ix : Nat) :=
  ix = 4 ∨ ix = 5 ∨ ix = 6 ∨ ix = 7+i.toNat ∨
    (7 ≤ ix ∧ target (position s p xs i) = 1 ∧
      Venue.Tick.pageKey e (rows s p xs).layout (shard (rows s p xs).exec)
        (site (position s p xs i) (rows s p xs).layout) =
          some (BankTable.record s p xs ix).account.key)

def Outside (s : SvmState) (p i : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (j : Ptr) :=
  ∀ ix, ix < xs.length → writes s p i xs e ix →
    ¬ inSpanNat (data p xs ix) (descriptor xs ix).dataLen.toNat j

variable (h : Posted s w p len ctx i xs e packed used)
    (start : Start s w p len ctx i xs packed)
    (move : Movement s w d z p len ctx i xs e packed used g)
    (free : Outside s p i xs e j)
include h start move free

theorem page (live : target (position s p xs i) = 1) :
    TickPatch.outside (d.readU64 (ctx+416))
      (site (position s p xs i) (rows s p xs).layout).offset j := by
  obtain ⟨v,k,raw,acc,_,prep,picked,hit,arrival,bank,_⟩ := move.live live
  obtain ⟨ix,lo,lt,eq,rfl⟩ := located h.context.movement (postedBank h) start.head prep picked
  have key : (BankTable.record s p xs ix).account.key = k := by
    have same := (RiskWire.lookup_bound hit.2.1).2
    rw [← eq] at same
    exact same
  have selected : writes s p i xs e ix :=
    .inr (.inr (.inr (.inr ⟨lo,live,by rw [key];exact hit.1⟩)))
  have width := arrival.size
  rw [← eq,BankTable.size] at width
  have safe := free ix lt selected
  rw [width] at safe
  rw [bank.page]
  exact TickHandoff.outsidePage (TickCounter.layout bank.cell.data bank.cell.size bank.cell.off) safe

theorem membership (fixed : CancelGateInput.Input s p xs len e)
    (high : 0x400000000 ≤ j.toNat) : z.mem j = s.mem j := by
  have recFree := free 5 fixed.exec.index (.inr (.inl rfl))
  rw [fixed.exec.width] at recFree
  have limit : (data p xs 5).toNat+124 ≤ 2^64 := h.context.movement.endAt
  have pos : (data p xs 5+81).toNat = (data p xs 5).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have moveKeep := move.effect.keep j (Nat.le_trans h.context.movement.hi high)
    (by unfold inSpanNat at *;omega) (page h start move free)
  have outside := (serialized h.edit).outside j high
  refine moveKeep.trans (outside ?_)
  intro ix lt same
  exact free ix lt (.inr (.inr (.inr (.inl same))))

end Program.CancelSealWrites
