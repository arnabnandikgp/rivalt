import BankCount

namespace Program.BankArity
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankExtra BankCount OwnerEvents
variable {xs : List SerializedAccSpec}

/-! Neither selector can fall through into a three-account cash
movement or child retirement. The no-log result is pre-rollback. -/
theorem extra (wire : ValidSerializedInput s p xs len) (three : xs.length = 3)
    (size : 8 ≤ len) (tag : two (s.readU64 (OwnerPair.message p xs))) :
    Refused s p := by
  by_cases ok : s.mem (accPtr p xs 0) = ABI.nonDupMarker ∧
      s.readU8 (accPtr p xs 0+ABI.accIsSignerOffset) ≠ 0
  · have step := OwnerRoutes.entry wire three ok.1 ok.2 size
    obtain ⟨code,u,err,trace⟩ := BankExtra.route (accPtr p xs 0) (accPtr p xs 1)
      (accPtr p xs 2) (OwnerPair.message p xs) (OwnerPair.program p xs len) _ len tag s
    have failed := step.trans err
    exact ⟨code,u,failed,trace,by rw [failed];rfl⟩
  exact nonsigner wire three ok

theorem tag (wire : ValidSerializedInput s p xs len) (size : 8 ≤ len)
    (request : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag) :
    two (s.readU64 (OwnerPair.message p xs)) := by
  have top : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    wire.accPtr_toNat (Nat.le_refl _)
  have limit := wire.noWrap
  have base : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have im : BytesAt s (OwnerPair.message p xs) (message s p xs len) := image (by omega)
  have le : 8 ≤ (message s p xs len).length := by
    rw [message,length]
    exact (UInt64.le_iff_toNat_le ..).mp size
  rcases request with left | right
  · exact .inl ((AccountImage.tagEq im le _).mpr left)
  · exact .inr ((AccountImage.tagEq im le _).mpr right)

theorem refused (wire : ValidSerializedInput s p xs len)
    (count : xs.length ≠ 2) (size : 8 ≤ len)
    (request : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag) :
    Refused s p := by
  by_cases three : xs.length = 3
  · exact extra wire three size (tag wire size request)
  have err := other wire count three
  exact ⟨_,s,err,rfl,by rw [err];rfl⟩

end Program.BankArity
