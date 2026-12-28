import BankMandate
import BankRetire

namespace Program.BankPolicy
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! State admission without any output witness or executable guard. -/
def room (m : Raw) := (word m 101).toNat+1 < 2^64

def empty (m : Raw) :=
  byte m 79 = 0 ∧ word m 83 = 0 ∧ read m.data 99 2 = 0 ∧
  word m 91 = 0 ∧ word m (154+96*read m.data 150 4) = 0 ∧
  ∀ i, i < read m.data 150 4 → OwnerFrame.Unencumbered m.data (154+96*i)

theorem revision : room m ↔ ∃ n : UInt64, n.toNat = (word m 101).toNat+1 := by
  constructor
  · intro bound
    exact ⟨UInt64.ofNat _,Nat.mod_eq_of_lt bound⟩
  · rintro ⟨n,eq⟩
    unfold room
    rw [← eq]
    exact n.toNat_lt

theorem retiring : (∃ res, OwnerContract.Retired r o m res) ↔
    OwnerContract.Active r o m ∧ empty m ∧ room m := by
  rw [revision]
  constructor
  · rintro ⟨_,active,kind,flat,cash,child,n,inc,_⟩
    exact ⟨active,⟨kind,cash,child,(OwnerFrame.everySlot _).mp flat⟩,n,inc⟩
  · rintro ⟨active,⟨kind,cash,child,flat⟩,n,inc⟩
    exact ⟨_,active,kind,(OwnerFrame.everySlot _).mpr flat,cash,child,n,inc,rfl⟩

theorem granting {ix : Bytes} : (∃ res, OwnerContract.Delegated r now o m ix res) ↔
    OwnerContract.Active r o m ∧ BankMandate.legitimate (BankMandate.decodeAt ix 8) m now.time ∧
    room m := by
  rw [revision]
  constructor
  · rintro ⟨_,active,terms,n,inc,_⟩
    exact ⟨active,terms,n,inc⟩
  · rintro ⟨active,terms,n,inc⟩
    exact ⟨_,active,terms,n,inc,rfl⟩

theorem retire (h : Invocation s p a d 8 r)
    (tag : message s p [a,d] 8 = OwnerRetire.closeTag) :
    GovernProof.Success (Owner.entry p s) ↔
      let margin := second s p a d
      OwnerContract.Active r (first s p a d) margin ∧ empty margin ∧ room margin :=
  (BankRetire.decision h tag).trans retiring

theorem grant (h : Invocation s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (time : s.unixTimestamp.toBitVec.toInt = now.time) :
    GovernProof.Success (Owner.entry p s) ↔
      let margin := second s p a d
      OwnerContract.Active r (first s p a d) margin ∧
      BankMandate.legitimate (BankMandate.decodeAt (message s p [a,d] 49) 8) margin now.time ∧
      room margin :=
  (BankGrant.decision h tag time).trans granting

end Program.BankPolicy
