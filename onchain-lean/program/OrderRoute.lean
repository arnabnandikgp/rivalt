import OrderQuiet

namespace Program.OrderRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (selector Selected)
open CollectSequence (bind refused)
open BankWire (message)
variable {s : SvmState} {p len h : Ptr} {xs : List SerializedAccSpec}

def body (x y pid n height : Ptr) : SolanaM Unit := do
  OrderClose.header x y pid
  OrderClose.address y pid
  OrderClose.authorized x y n height
  OrderClose.refund x y

theorem silent (x y pid n height : Ptr) : BankTrace.Silent (body x y pid n height) := by
  unfold body
  apply BankTrace.bind (OrderQuiet.start _ _ _)
  intro
  apply BankTrace.bind (OrderAddress.silent _ _)
  intro
  apply BankTrace.bind (OrderQuiet.control _ _ _ _)
  exact fun _ => OrderRefund.silent _ _

abbrev call (p len : Ptr) (xs : List SerializedAccSpec) (h : Ptr) :=
  body (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)
    (UInt64.ofNat xs.length) h

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 2) :
    OrderClose.run p h s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 2) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse2 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse2,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [OrderClose.run,bind (MakerRoute.num wire),refused stop]

theorem route (many : 2 ≤ xs.length) :
    OrderClose.run p h s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x089de72dc9be95ca)
      call p len xs h : SolanaM Unit) s := by
  rw [OrderClose.run,bind (MakerRoute.num wire),bind (wire.parse2_valid many)]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 2 ≤ xs.length) :
    OrderClose.run p h s = if Selected (message s p xs len) then call p len xs h s
      else if len ≥ 8 then .err Err.invalidAccountData s else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 8
  · have width : 8 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0x089de72dc9be95ca ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 width 0x089de72dc9be95ca
    have load : loadU64 (OwnerPair.message p xs) 0 s = .ok (s.readU64 (OwnerPair.message p xs)) s := by
      simp only [loadU64,UInt64.add_zero];rfl
    have yes : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true room,rfl⟩
    rw [bind yes,bind load,ite_eq_left room]
    by_cases good : Selected (message s p xs len)
    · rw [ite_eq_left good,sig.mpr good.2];rfl
    · have no := mt sig.mp (fun k => good ⟨width,k⟩)
      rw [ite_eq_right good,beq_eq_false_iff_ne.mpr no];rfl
  · have no : ¬Selected (message s p xs len) :=
      fun k => room (UInt64.le_iff_toNat_le.mpr (size ▸ k.1))
    rw [ite_eq_right no,ite_eq_right room,decide_eq_false room];rfl

end Program.OrderRoute
