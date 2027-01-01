import CancelSealPage

namespace Program.CancelSealArrival
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
open CancelIsolatedIndex (rest)
variable {s t v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {n : Nat} {packed : Bool}
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position)
open CancelClockLookup (depth)
variable {z : SvmState} {ctx : Ptr}
open CancelClockLookup (order)
variable {used : List Key} {layout : Raw}
open CancelRenewPosted (Posted changed)
open CancelArrivalReceipt (Changed)
variable {d y : SvmState} {g : Nat} {k : Key} {raw : Raw}
open CancelRenewSequence (Bumped)
variable {ma : Raw}
open CancelRenewBridge (Saved)
open CancelRenewPage (located)
open CancelSealPage (data beforeTail separated postedBank original)

structure ReadyToStore (s y : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  order : BytesAt y (data p xs 6) (rows s p xs).order.data
  above : y.stackSp.toNat ≤ (data p xs 6).toNat
  room : 232 ≤ y.stackSp.toNat

structure Start (s w : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec) (packed : Bool) : Prop where
  head : (changed s w p len i xs packed).readU64 (ctx+152) = accPtr p xs 7
  room : 864 ≤ w.stackSp.toNat

def Movement (s w d z : SvmState) (p len ctx i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) (used : List Key) (g : Nat) :=
  let t := changed s w p len i xs packed
  Changed t d z ctx (data p xs 5) (dataPtr (cursor p xs i)) (data p xs 3)
    e (position s p xs i) (rows s p xs).exec (rows s p xs).layout (rest t p xs) used g

variable (fixed : CancelGateInput.Input s p xs len e)
    (h : Posted s w p len ctx i xs e packed used)
    (start : Start s w p len ctx i xs packed)
    (out : Movement s w d z p len ctx i xs e packed used g)
include fixed h start out

theorem kept (j : Ptr) (lo : (data p xs 6).toNat ≤ j.toNat)
    (hi : j.toNat < (data p xs 6).toNat+(rows s p xs).order.data.length) :
    z.mem j = (changed s w p len i xs packed).mem j := by
  obtain ⟨_,sep,high⟩ := separated fixed h
  have limit := (data p xs 6).toNat_lt
  have pos : (data p xs 5+81).toNat = (data p xs 5).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  refine out.effect.keep j (by omega) (by unfold inSpanNat;omega) ?_
  intro live
  obtain ⟨v,k,raw,acc,_,prep,picked,_,_,bank,_⟩ := out.live live
  have slot := located h.context.movement (postedBank h) start.head prep picked
  have bound : (data p xs 6).toNat+(rows s p xs).order.data.length ≤ (dataPtr acc).toNat :=
    beforeTail h.edit.bank slot
  have lay := TickCounter.layout bank.cell.data bank.cell.size bank.cell.off
  rw [bank.page]
  apply TickHandoff.outsidePage lay
  change ¬inSpanNat (dataPtr acc) 4393 j
  unfold inSpanNat
  omega

theorem preserved (bump : Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
    (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g) :
    ReadyToStore s y p xs := by
  obtain ⟨parent,sep,high⟩ := separated fixed h
  have level := out.effect.level
  rw [h.edit.level] at level
  have n : CancelArrivalFrame.depth (position s p xs i) ≤ 632 := by
    unfold CancelArrivalFrame.depth
    split <;> decide
  have room := start.room
  have low := h.context.movement.view.lo
  rw [h.edit.level] at low
  refine ⟨FundEvent.move (original fixed h) ?_,by rw [bump.effect.level];omega,
    by rw [bump.effect.level];omega⟩
  intro j ge lt
  exact (bump.effect.keep j (.inr (by omega)) (.inr (by omega))).trans
    (kept fixed h start out j ge lt)

omit out in
theorem ready (saved : Saved s w y p len ctx i xs e packed used) :
    ReadyToStore s y p xs := by
  unfold Saved at saved
  rw [← CancelRenewRows.exactRows h] at saved
  obtain ⟨d,z,g,change,bump⟩ := saved
  exact preserved fixed h start change bump

end Program.CancelSealArrival
