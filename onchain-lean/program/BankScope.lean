import BankCalls

namespace Program.BankScope
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! A consumer checking the current sequence cannot reuse a signed
sequence from before the grant. This does not assume that all consumers
check a sequence. Resting and payout instructions have distinct guards. -/
open BankMandate BankCalls

def current (m : Raw) (expected : UInt64) (who : Key) (time : Int) (bit : UInt8) :=
  expected = word m 101 ∧ active (decodeAt m.data 109) who time bit

theorem replaced {out : Raw} {ix : Bytes}
    (inc : (word out 101).toNat = (word m 101).toNat+1)
    (copy : decodeAt out.data 109 = decodeAt ix 8) :
    (∀ who time bit, ¬ current out (word m 101) who time bit) ∧
    (∀ seq who time bit, current out seq who time bit ↔
      seq.toNat = (word m 101).toNat+1 ∧ active (decodeAt ix 8) who time bit) := by
  have diff : word m 101 ≠ word out 101 := by
    intro eq
    rw [eq] at inc
    omega
  refine ⟨fun _ _ _ yes => diff yes.1,?_⟩
  intro seq who time bit
  rw [current,copy,← inc,UInt64.toNat_inj]

variable (h : Context s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (op : Owner.entry p s = .ok () t)
include h tag op

theorem changed :
    let original := second s p a d
    let out := second t p a d
    let request := decodeAt (message s p [a,d] 49) 8
    (∀ who time bit, ¬ current out (word original 101) who time bit) ∧
    (∀ seq who time bit, current out seq who time bit ↔
      seq.toNat = (word original 101).toNat+1 ∧ active request who time bit) := by
  obtain ⟨one,two,size,_⟩ := BankCalls.committed h op
  have link := invocation h one two size
  have receipt := BankReadback.delegation (now := clock s) link tag rfl op
  have copy := stored (now := clock s) link tag rfl op
  exact replaced (m := second s p a d) (out := second t p a d) (ix := message s p [a,d] 49)
    receipt.2.2.1 copy.1

theorem revoked (off : (decodeAt (message s p [a,d] 49) 8).flags = 0) :
    ∀ who time bit, ¬ active (decodeAt (second t p a d).data 109) who time bit := by
  obtain ⟨one,two,size,_⟩ := BankCalls.committed h op
  have link := invocation h one two size
  have copy := stored (now := clock s) link tag rfl op
  intro who time bit
  rw [copy.1]
  exact disabled (.inl off)

end Program.BankScope
