import BankReadback

namespace Program.BankMandate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! The stored scope has no rights inherited from the previous
delegate. Execution still checks the relevant permission at the time
of use and may impose additional requirements. -/
structure Mandate where
  address : Key
  expiry : Int
  flags : UInt8

def decodeAt (data : Bytes) (i : Nat) : Mandate :=
  ⟨BitVec.ofNat 256 (read data i 32),RiskWire.signed data (i+32) 8,UInt8.ofNat (read data (i+40) 1)⟩

def active (v : Mandate) (who : Key) (time : Int) (bit : UInt8) : Prop :=
  who = v.address ∧ time < v.expiry ∧ v.flags &&& bit ≠ 0

def legitimate (v : Mandate) (m : Raw) (time : Int) :=
  (v.flags = 0 ∧ v.address = 0 ∧ v.expiry = 0) ∨
  (0 < v.flags ∧ v.flags ≤ (if byte m 79 == 1 then 15 else 7) ∧ v.address ≠ 0 ∧ time < v.expiry)

theorem disabled {v : Mandate} {who : Key} {now : Int} {bit : UInt8}
    (off : v.flags = 0 ∨ v.expiry ≤ now ∨ who ≠ v.address ∨ v.flags &&& bit = 0) :
    ¬ active v who now bit := by
  rintro ⟨rfl,live,yes⟩
  rcases off with z | no | bad | no
  · simp [z] at yes
  · exact (Int.not_lt.mpr no) live
  · exact bad rfl
  · exact yes no

theorem maker {v : Mandate} {who : Key} {time now : Int}
    (ok : legitimate v m time) (use : active v who now 8) : byte m 79 = 1 := by
  apply Classical.byContradiction
  intro no
  have mask : ∀ f : UInt8, f ≤ 7 → f &&& 8 = 0 := by decide
  apply use.2.2
  apply mask
  simp [legitimate,no] at ok
  grind

theorem fields {data ix : Bytes} (copy : ∀ k n, k+n ≤ 41 →
    read data (109+k) n = read ix (8+k) n) : decodeAt data 109 = decodeAt ix 8 := by
  have key : read data 109 32 = read ix 8 32 := copy 0 32 (by decide)
  have expiry := copy 32 8 (by decide)
  have flags := copy 40 1 (by decide)
  simp only [decodeAt,RiskWire.signed,key,expiry,flags]

theorem copied {ix : Bytes} {out : Raw} {z : OwnerContract.Result}
    (valid : OwnerContract.Delegated r now o m ix z)
    (copy : ∀ k n, k+n ≤ 41 → read out.data (109+k) n = read ix (8+k) n) :
    let req := decodeAt ix 8
    let v := decodeAt out.data 109
    v = req ∧ legitimate v m now.time ∧
    (∀ who time bit, active v who time bit ↔ active req who time bit) ∧
    (∀ who time, active v who time 8 → byte m 79 = 1) := by
  have good : legitimate (decodeAt ix 8) m now.time := valid.2.1
  dsimp only
  rw [fields copy]
  exact ⟨rfl,good,fun _ _ _ => Iff.rfl,fun _ _ yes => maker good yes⟩

open BankPair BankWire
variable (h : Invocation s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (time : s.unixTimestamp.toBitVec.toInt = now.time)
include h tag time

theorem stored (op : Owner.entry p s = .ok () t) :
    let req := decodeAt (message s p [a,d] 49) 8
    let v := decodeAt (second t p a d).data 109
    v = req ∧ legitimate v (second s p a d) now.time ∧
    (∀ who time bit, active v who time bit ↔ active req who time bit) ∧
    (∀ who time, active v who time 8 → byte (second s p a d) 79 = 1) := by
  have receipt := BankReadback.delegation h tag time op
  exact copied (out := second t p a d) receipt.2.1 receipt.2.2.2.2.2.1

end Program.BankMandate
