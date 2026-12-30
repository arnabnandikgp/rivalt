import BankWithdrawalLimit

namespace Program.BankWithdrawalSlot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open CollectSearch
variable {bs : List Raw}

variable (h : BankObserved.Input s p xs len)
include h

theorem input : ValidSerializedInput (CollectTable.input s) p xs len := by
  obtain ⟨lo,hi,sz,n,slots,len⟩ := h.wire
  refine ⟨lo,hi,sz,n,?_,len⟩
  intro k hk
  have whole := slots k hk
  unfold ValidAccSlot at whole ⊢
  split <;> split at whole <;> first | exact whole | contradiction

theorem stable (f : Frame s t used) : Stable s t :=
  fun j ge => f.keep j (Nat.le_trans h.low ge)

variable (idx : i < xs.length) (orig : (descriptor xs i).isDup = false)
include idx orig

theorem limit : (accPtr p xs i).toNat+331 < 2^64 := by
  have := (BankFundSpace.slot h idx orig).pad
  have := (accPtr p xs (i+1)).toNat_lt
  omega

theorem image (passive : (descriptor xs i).isExecutable = 0) :
    Image (CollectTable.input s) (accPtr p xs i) (BankTable.record s p xs i) :=
  ((BankSlot.setup (input h) (Nat.le_refl _) (BankTable.member idx) orig).1).image
    (Nat.le_refl _) (by
      change ((descriptor xs i).isExecutable != 0) = false
      rw [passive];rfl)

theorem entry (f : Frame s t used) :
    Entry t (accPtr p xs i) (BankTable.record s p xs i) := by
  have a := (BankSlot.setup (input h) (Nat.le_refl _) (BankTable.member idx) orig).1
  have b := BankLayout.slot h.wire (BankTable.member idx) orig
  have lo := b.2.1
  have fit := limit h idx orig
  have fixed := stable h f
  have valid := BankFrame.header b.1 orig
    (fun j ge _ => fixed j (Nat.le_trans lo ge)) (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [orig])] at valid
  have frame : Frame (CollectTable.input s) (CollectTable.input t) 0 := ⟨rfl,fixed,f.trace⟩
  refine ⟨lo,fit,valid.1,(keyAfter a.info.address frame).bytes.data,?_⟩
  rw [BankTable.size,UInt64.ofNat_toNat]
  exact valid.2.2.2.2.2.2.2.1

theorem following (f : Frame s t used) :
    CollectSearch.following (accPtr p xs i) (BankTable.record s p xs i) = accPtr p xs (i+1) := by
  have eq := (advance (entry h idx orig f)).symm.trans (BankWithdrawalCursor.next h f idx)
  exact (SvmStep.ok.inj eq).1

end Program.BankWithdrawalSlot
