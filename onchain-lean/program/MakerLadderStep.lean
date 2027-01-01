import MakerRegionInput

namespace Program.MakerLadderStep
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionInput MakerRegionRule

def run (p size : Ptr) (i : Nat) (v : Ptr) (n : Nat) : SolanaM Unit :=
  match n with
  | 0 => pure ()
  | n+1 => do
    let next ← MakerCurve.region p size (UInt64.ofNat i) v
    run p size (i+1) next n

def Range (x : Bytes) (k count i n : Nat) :=
  ∀ j, i ≤ j → j < i+n → ValidAt x k count j

def Checked (s : SvmState) (step : SvmStep Unit) (good : Prop) :=
  (good ∧ step = .ok () s) ∨ (¬ good ∧ step = .err 6004 s)

theorem range {n : Nat} :
    Range x k count i (n+1) ↔ ValidAt x k count i ∧ Range x k count (i+1) n := by
  constructor
  · intro all
    exact ⟨all i (by omega) (by omega),fun j ge lt => all j (by omega) (by omega)⟩
  · rintro ⟨head,tail⟩ j ge lt
    by_cases same : i = j
    · exact same ▸ head
    exact tail _ (by omega) (by omega)

theorem region (im : BytesAt s p x) (width : k+192 ≤ x.length) (cap : count ≤ 8) (idx : i < 8)
    (prior : i < count → previous.toNat = carry x k i) :
    let op := MakerCurve.region (ptr p k) (UInt64.ofNat count) (UInt64.ofNat i) previous s
    (ValidAt x k count i ∧ ∃ n : Ptr, op = .ok n s ∧
      (i+1 < count → n.toNat = carry x k (i+1))) ∨
      (¬ValidAt x k count i ∧ op = .err 6004 s) := by
  have reads := inputs im width cap idx prior
  have yes : (∃ n, MakerRegionStep.value s (ptr p k) (UInt64.ofNat count) (UInt64.ofNat i)
      previous = some n) ↔ ValidAt x k count i := accepted reads
  simp only [MakerRegionStep.load]
  cases val : MakerRegionStep.value s (ptr p k) (UInt64.ofNat count) (UInt64.ofNat i) previous with
  | none =>
    refine .inr ⟨?_,rfl⟩
    intro valid
    obtain ⟨_,ok⟩ := yes.mpr valid
    cases (val.symm.trans ok)
  | some n =>
    exact .inl ⟨yes.mp ⟨n,val⟩,n,rfl,fun hi => carried reads (by omega) val⟩

theorem checked (im : BytesAt s p x) (width : k+192 ≤ x.length) (cap : count ≤ 8)
    (n : Nat) (fit : i+n ≤ 8) (prior : i < count → previous.toNat = carry x k i) :
    Checked s (run (ptr p k) (UInt64.ofNat count) i previous n s) (Range x k count i n) := by
  induction n generalizing i previous with
  | zero => exact .inl ⟨by intro j ge lt;omega,rfl⟩
  | succ n ih =>
    rw [range,run]
    rcases region im width cap (i := i) (by omega) prior with ⟨yes,w,ok,next⟩|⟨bad,err⟩
    · rw [MakerClock.bind ok]
      rcases ih (by omega) next with ⟨good,done⟩|⟨no,failed⟩
      · exact .inl ⟨⟨yes,good⟩,done⟩
      · exact .inr ⟨fun all => no all.2,failed⟩
    · refine .inr ⟨fun both => bad both.1,?_⟩
      simp only [Bind.bind,SolanaM.bind,err]

end Program.MakerLadderStep
