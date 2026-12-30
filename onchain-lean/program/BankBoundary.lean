import BankObservationReceipt

namespace Program.BankBoundary
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable ObserveProject
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key} {a b r f : Raw}

/-! Read the boundary record by the count found in the bank, then
recompute its location from the output. A late sample may only replace
the two acceptance words, even when the count uses the full capacity. -/
def offset (b : Raw) := 67 + 4*read b.data 63 4
def snapshot (e : Env) (r : Raw) :=
  field r 135 16 ++ field r 127 8 ++ encode 8 (e.clock.time % 2^64).toNat ++ field r 79 40
def stamp (e : Env) := encode 8 (e.clock.time % 2^64).toNat ++ encode 8 e.clock.slot
def deadline (a : Raw) := RiskWire.signed a.data 205 8
def boundary (b : Raw) := field b (offset b) 72

structure Stored (e : Env) (a r b f : Raw) : Prop where
  position : offset f = offset b
  valid : 67 ≤ offset f ∧ offset f+88 ≤ 283
  length : f.data.length = 283
  same : ∀ i n, (i+n ≤ offset b ∨ offset b+88 ≤ i) → field f i n = field b i n
  latest : field f (offset f+72) 16 = stamp e
  retained : boundary f = if e.clock.time ≤ deadline a then snapshot e r else boundary b
  unchanged : deadline r = deadline a

theorem sameDeadline (keep : BankRefreshFields.Kept a r) : deadline r = deadline a := by
  have same : read r.data 205 8 = read a.data 205 8 :=
    congrArg decode (keep 205 8 (by decide) (by decide) (by decide))
  simp only [deadline,RiskWire.signed,same]

theorem snapshotSize (sz : r.data.length = 243) (e : Env) :
    (snapshot e r).length = 72 := by simp [snapshot,field,sz,width]

theorem stampSize (e : Env) : (stamp e).length = 16 := by simp [stamp,width]

end Program.BankBoundary
