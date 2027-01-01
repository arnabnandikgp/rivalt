import BudgetOpenRule

namespace Program.BudgetOpenFields
open LeanSVM Venue Wire CashAccounts
open BudgetOpenRule

/-- Decode the actual Borsh image, including the untouched assignment.
The maximum is an unsigned lot count. No collateral cap is imposed. -/
structure Fields (data msg : Bytes) (market : Key) (bump : UInt8) : Prop where
  width : data.length = 76
  identity : data.take 10 = [40,78,157,206,244,6,41,70,7,bump]
  key : Wire.read data 10 32 = market.toNat
  maximum : Wire.read data 42 8 = Wire.read msg 8 8
  stress : Wire.read data 50 2 = Wire.read msg 16 2
  revision : Wire.read data 52 8 = 1
  assigned : Wire.read data 60 8 = 0
  sequence : Wire.read data 68 8 = 1

theorem readback (f : Fixed) {msg : Bytes} (wide : 18 ≤ msg.length) (bump : UInt8) :
    Fields (created f msg bump) msg f.market.raw.account.key bump := by
  have args : (msg.drop 8).take 10 =
      encode 8 (Wire.read msg 8 8) ++ encode 2 (Wire.read msg 16 2) := by
    apply List.append_cancel_left (as := msg.take 8)
    rw [← List.append_assoc,BankCreateTerms.extract _ _ _ (by omega),
      BankCreateTerms.extract _ _ _ (by omega),← List.take_add]
  unfold created
  rw [args]
  refine ⟨?_,rfl,?_,?_,?_,rfl,rfl,rfl⟩
  · simp [Governance.asBytes,width]
  · exact roundTrip 32 _ f.market.raw.account.key.isLt
  · exact roundTrip 8 _ (OwnerDelegate.readBound msg 8 8)
  · exact roundTrip 2 _ (OwnerDelegate.readBound msg 16 2)

end Program.BudgetOpenFields
