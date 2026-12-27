import Pilot.Custody
import LeanSVM.Verify.Layout
import LeanSVM.Verify.LoopAutoCore
import LeanSVM.Verify.StructUpdateAuto

/-! Source evidence for the fixed-size market walk. The compiler's independent
frame and call checks remain mandatory. -/
set_option autoImplicit false
namespace Pilot.CustodyWalk
open LeanSVM LeanSVM.Verify Pilot.Custody

/-- Derive the stride from the actual successful record reader. In particular,
a duplicate slot cannot be advanced using a full-length header. -/
theorem readStep {s t : SvmState} {p pid size tag data : Ptr}
    (run : record p pid size tag s = .ok data t) :
    t = s ∧ data = AccountView.dataPtr p ∧
      AccountView.nextCursor p s =
        .ok (p + ((size + ABI.accStrideRoundAdd) &&& ABI.align8Mask)) s := by
  simp [record, check, AccountView.requireNonDup, AccountView.dataLen,
    bind_ok_iff, require_ok_iff, pubkeyEq_ok_iff, LoopAuto.map_ok_iff] at run
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, ⟨marker, rfl⟩, _, ⟨_, rfl⟩, _, _, ⟨rfl, rfl⟩, _,
    ⟨len, rfl⟩, _, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, ⟨_, rfl⟩, rfl⟩ := run
  simp [nextCursor_ok_iff, marker, len]

private theorem indexStep {s t : SvmState} {i : Nat} {input ixLen p pid size tag data : Ptr}
    {accs : List SerializedAccSpec} (h : ValidSerializedInput s input accs ixLen)
    (inside : i < accs.length) (atIndex : p = accPtr input accs i)
    (run : record p pid size tag s = .ok data t) :
    p + ((size + ABI.accStrideRoundAdd) &&& ABI.align8Mask) = accPtr input accs (i + 1) := by
  have step := (readStep run).2.2
  rw [atIndex, h.nextCursor_at inside] at step
  rw [atIndex]
  exact (SvmStep.ok.inj step).1.symm

def cursor (input : Ptr) (i : Nat) : Ptr :=
  input + portfolioStart + UInt64.ofNat (i * marketStride.toNat)

def second (p : Ptr) : Ptr := p + ABI.accFixedStride + 56
def third (p : Ptr) : Ptr := second p + ABI.accFixedStride + 248
def index (i : Nat) : Nat := 9 + 3 * i

/-- The three record calls in settle, before the writes to this market.
No account index, non-duplication or data-length assumption is made here. -/
def Reads (s : SvmState) (p pid : Ptr) : Prop :=
  ∃ a b c t u v,
    record p pid 51 0xc2a4605fd77b7d00 s = .ok a t ∧
    record (second p) pid 243 0x0daa795200b17e82 t = .ok b u ∧
    record (third p) pid 88 0x51b763cb3a2c481a u = .ok c v

/-- Extract the actual reads from settle. The later financial checks and
writes need no assumption about their effects for this implication. -/
theorem settleReads {s t : SvmState} {p slot pid domain id : Ptr}
    (run : settle p slot pid domain id s = .ok () t) : Reads s p pid := by
  unfold settle at run
  obtain ⟨_, _, load, run1⟩ := (bind_ok_iff _ _ _ _ _).mp run
  obtain ⟨_, rfl⟩ := (loadU32_ok_iff _ _ _ _ _).mp load
  obtain ⟨_, _, guard1, run2⟩ := (bind_ok_iff _ _ _ _ _).mp run1
  obtain ⟨_, rfl⟩ := (require_ok_iff _ _ _ _ _).mp guard1
  obtain ⟨_, _, a, run3⟩ := (bind_ok_iff _ _ _ _ _).mp run2
  obtain ⟨_, _, move3, run4⟩ := (bind_ok_iff _ _ _ _ _).mp run3
  obtain ⟨rfl, _⟩ := (nextCursor_ok_iff _ _ _ _).mp move3
  obtain ⟨_, _, guard4, run5⟩ := (bind_ok_iff _ _ _ _ _).mp run4
  obtain ⟨_, rfl⟩ := (require_ok_iff _ _ _ _ _).mp guard4
  obtain ⟨_, _, b, run6⟩ := (bind_ok_iff _ _ _ _ _).mp run5
  obtain ⟨_, _, move6, run7⟩ := (bind_ok_iff _ _ _ _ _).mp run6
  obtain ⟨rfl, _⟩ := (nextCursor_ok_iff _ _ _ _).mp move6
  obtain ⟨_, _, guard7, run8⟩ := (bind_ok_iff _ _ _ _ _).mp run7
  obtain ⟨_, rfl⟩ := (require_ok_iff _ _ _ _ _).mp guard7
  obtain ⟨_, _, c, _⟩ := (bind_ok_iff _ _ _ _ _).mp run8
  exact ⟨_, _, _, _, _, _, a, b, c⟩

private theorem dropRead {α : Type} {s t : SvmState} {m : SolanaM α} {k : α → SolanaM Unit}
    (run : (m >>= k) s = .ok () t)
    (read : ∀ {x u}, m s = .ok x u → u = s) : ∃ x, k x s = .ok () t := by
  obtain ⟨x, u, first, last⟩ := (bind_ok_iff _ _ _ _ _).mp run
  rw [read first] at last
  exact ⟨x, last⟩

/-- The write order matters because the sequence is read after the other
three stores. This statement needs no disjointness premise. -/
def collected (s : SvmState) (slot pool : Ptr) : SvmState :=
  ((s.writeU64 (slot + 44) 0).writeU64 (slot + 52) 0).writeU64 (pool + 48) 1000000000000

set_option maxRecDepth 4096 in
set_option maxHeartbeats 1200000 in
theorem settleWrites {s t : SvmState} {p slot pid domain id : Ptr}
    (run : settle p slot pid domain id s = .ok () t) :
    let pool := AccountView.dataPtr (third p)
    let u := collected s slot pool
    let seq := u.readU64 (pool + 80)
    seq.toNat + 1 < 2 ^ 64 ∧ t = u.writeU64 (pool + 80) (seq + 1) := by
  unfold settle check at run
  -- Erase a leading action only after proving it preserves the entire state.
  repeat
    have next := dropRead run (by
      intro x u h
      with_reducible first
      | exact (readStep h).1
      | exact ((require_ok_iff _ _ _ _ _).mp h).2
      | exact ((nextCursor_ok_iff _ _ _ _).mp h).1
      | exact ((pubkeyEq_ok_iff _ _ _ _ _).mp h).2
      | exact ((loadU8_ok_iff _ _ _ _ _).mp h).2
      | exact ((loadU16_ok_iff _ _ _ _ _).mp h).2
      | exact ((loadU32_ok_iff _ _ _ _ _).mp h).2
      | exact ((loadU64_ok_iff _ _ _ _ _).mp h).2)
    clear run
    obtain ⟨_, run⟩ := next
  simp only [bind_ok_iff, storeU64_ok_iff, loadU64_ok_iff, checkedAdd64_ok_iff] at run
  obtain ⟨_, _, rfl, _, _, rfl, _, _, rfl, _, _, ⟨rfl, rfl⟩,
    _, _, ⟨bound, rfl, _, rfl⟩, writes⟩ := run
  exact ⟨bound, writes⟩

theorem advance {s : SvmState} {input ixLen pid : Ptr} {i : Nat}
    {accs : List SerializedAccSpec} (h : ValidSerializedInput s input accs ixLen)
    (inside : index i + 3 ≤ accs.length)
    (start : cursor input i = accPtr input accs (index i))
    (reads : Reads s (cursor input i) pid) :
    second (cursor input i) = accPtr input accs (index i + 1) ∧
    third (cursor input i) = accPtr input accs (index i + 2) ∧
    cursor input (i + 1) = accPtr input accs (index (i + 1)) := by
  obtain ⟨_, _, _, t, u, _, a, b, c⟩ := reads
  have ht := (readStep a).1
  subst t
  have hu := (readStep b).1
  subst u
  have two : second (cursor input i) = accPtr input accs (index i + 1) := by
    rw [second, UInt64.add_assoc]
    have e := indexStep h (by omega) start a
    rw [show ((51 : UInt64) + ABI.accStrideRoundAdd) &&& ABI.align8Mask =
        ABI.accFixedStride + 56 by decide] at e
    exact e
  have three : third (cursor input i) = accPtr input accs (index i + 2) := by
    rw [third, UInt64.add_assoc]
    have e := indexStep h (by omega) two b
    rw [show ((243 : UInt64) + ABI.accStrideRoundAdd) &&& ABI.align8Mask =
        ABI.accFixedStride + 248 by decide] at e
    exact e
  refine ⟨two, three, ?_⟩
  have eq : index (i + 1) = index i + 2 + 1 := by unfold index; omega
  rw [eq, ← indexStep h (by omega) three c]
  simp only [third, second, cursor, Nat.succ_mul, UInt64.ofNat_add,
    UInt64.ofNat_toNat, UInt64.add_assoc]
  rfl

/-- Premises for the market walk alone. A caller must still establish the
initial token cursor, the count, all successful settlement calls and the
continued validity of the same serialized headers after preceding writes. -/
structure Trace (input : Ptr) (accs : List SerializedAccSpec) (n : Nat) : Prop where
  bound : n ≤ 16
  count : accs.length = 9 + 3 * n
  start : ∃ s, ValidSerializedInput s input accs 16 ∧
    AccountView.nextCursor (accPtr input accs 8) s = .ok (input + portfolioStart) s
  calls : ∀ i, i < n → ∃ s slot pid domain t, ValidSerializedInput s input accs 16 ∧
    settle (cursor input i) slot pid domain (UInt64.ofNat i) s = .ok () t

variable {input : Ptr} {accs : List SerializedAccSpec} {n : Nat}

/-- All prefix boundaries coincide with the actual ABI offsets, including
the address immediately following the last settlement shard. -/
theorem prefixAt (h : Trace input accs n) (i : Nat) (le : i ≤ n) :
    cursor input i = accPtr input accs (index i) := by
  have len := h.count
  induction i with
  | zero =>
    obtain ⟨_, valid, step⟩ := h.start
    rw [valid.nextCursor_at (by omega)] at step
    simpa [cursor, index] using (SvmStep.ok.inj step).1.symm
  | succ i ih =>
    obtain ⟨_, _, _, _, _, valid, call⟩ := h.calls i le
    exact (advance valid (by unfold index; omega) (ih (by omega)) (settleReads call)).2.2

theorem portfolio (h : Trace input accs n) :
    accs.length ≤ 57 ∧ cursor input n = afterAccsPtr input accs ∧
    ∀ i, i < n →
      cursor input i = accPtr input accs (index i) ∧
      second (cursor input i) = accPtr input accs (index i + 1) ∧
      third (cursor input i) = accPtr input accs (index i + 2) := by
  have len := h.count
  have limit := h.bound
  refine ⟨by omega, ?_, ?_⟩
  · rw [prefixAt h n (by omega), show index n = accs.length from len.symm]
    rfl
  · intro i lt
    obtain ⟨_, _, _, _, _, valid, call⟩ := h.calls i lt
    have start := prefixAt h i (by omega)
    have out := advance valid (by unfold index; omega) start (settleReads call)
    exact ⟨start, out.1, out.2.1⟩

end Pilot.CustodyWalk

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.CustodyWalk."
