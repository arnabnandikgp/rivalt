import CustodyFrame

/-! Connect the four batches in the executable collector to the settlement
induction. No assumption about how many of the sixteen calls actually run. -/
set_option autoImplicit false
namespace Pilot.CustodyCollect
open LeanSVM LeanSVM.Verify Pilot.Custody Pilot.CustodyWalk Pilot.CustodyFrame

variable {s t : SvmState} {input ctx : Ptr} {accs : List SerializedAccSpec}

private def Prefix (input ctx : Ptr) (accs : List SerializedAccSpec) (s : SvmState)
    (i : Nat) (t : SvmState) : Prop :=
  ∃ states : Nat → SvmState, states 0 = s ∧ states i = t ∧
    ∀ j, j < i → ∃ pid domain u v,
      settle (cursor input j) (crossSlot input accs j) pid domain (UInt64.ofNat j)
        (states j) = .ok () u ∧ states (j + 1) = u.writeU64 (ctx + 40) v

private theorem extend {i : Nat} {pid domain : Ptr} {u : SvmState}
    (pre : Prefix input ctx accs s i t)
    (call : settle (cursor input i) (crossSlot input accs i) pid domain
      (UInt64.ofNat i) t = .ok () u) (v : UInt64) :
    Prefix input ctx accs s (i + 1) (u.writeU64 (ctx + 40) v) := by
  obtain ⟨states, init, last, steps⟩ := pre
  refine ⟨fun j => if j ≤ i then states j else u.writeU64 (ctx + 40) v,
    by simpa using init, by simp; omega, ?_⟩
  intro j lt
  by_cases e : j = i
  · subst j
    exact ⟨pid, domain, u, v, by simpa [last] using call, by simp; omega⟩
  · simpa only [ite_eq_left (show j ≤ i by omega), ite_eq_left (show j + 1 ≤ i by omega)] using
      steps j (by omega)

private theorem compare {count : UInt64} {k : Nat} (bound : k ≤ 16) :
    count ≤ UInt64.ofNat k ↔ count.toNat ≤ k := by
  rw [UInt64.le_iff_toNat_le, UInt64.toNat_ofNat', Nat.mod_eq_of_lt (by omega)]

set_option maxRecDepth 4096 in
set_option maxHeartbeats 1600000 in
private theorem batch {k : Nat} {count : UInt64} {u : SvmState}
    (bound : k + 4 ≤ 16) (pre : Prefix input ctx accs s (min count.toNat k) t)
    (run : four ctx (cursor input k) (crossSlot input accs k) count (UInt64.ofNat k) t =
      .ok () u) : Prefix input ctx accs s (min count.toNat (k + 4)) u := by
  unfold four at run
  split at run
  · rename_i skip
    have le := (compare (k := k) (by omega)).mp skip
    obtain ⟨_, rfl⟩ := (pure_ok_iff _ _ _ _).mp run
    rwa [show min count.toNat (k + 4) = min count.toNat k by omega]
  rename_i go
  have g0 : k < count.toNat := Nat.lt_of_not_ge (mt (compare (k := k) (by omega)).mpr go)
  rw [show min count.toNat k = k by omega] at pre
  simp only [bind_ok_iff, loadU64_ok_iff, storeU64_ok_iff] at run
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, ⟨⟩, _, call0, x0, _, ⟨_, rfl⟩, y0, _,
    ⟨_, rfl⟩, _, _, rfl, run1⟩ := run
  have pre1 := extend pre call0 (x0 + y0 * 10)
  split at run1
  · rename_i skip
    have le : count.toNat ≤ k + 1 := (compare (k := k + 1) (by omega)).mp (by
      rw [UInt64.ofNat_add]; exact skip)
    obtain ⟨_, rfl⟩ := (pure_ok_iff _ _ _ _).mp run1
    rw [show min count.toNat (k + 4) = k + 1 by omega]
    exact pre1
  rename_i go1
  have g1 : k + 1 < count.toNat := by
    apply Nat.lt_of_not_ge
    intro le
    have ge := (compare (k := k + 1) (count := count) (by omega)).mpr le
    rw [UInt64.ofNat_add] at ge
    exact go1 ge
  simp only [bind_ok_iff, loadU64_ok_iff, storeU64_ok_iff] at run1
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, ⟨⟩, _, call1, x1, _, ⟨_, rfl⟩, y1, _,
    ⟨_, rfl⟩, _, _, rfl, run2⟩ := run1
  rw [show cursor input k + marketStride = cursor input (k + 1) by
        simp only [cursor, Nat.add_mul, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show crossSlot input accs k + 96 = crossSlot input accs (k + 1) by
        simp only [crossSlot, Nat.mul_add, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show UInt64.ofNat k + 1 = UInt64.ofNat (k + 1) by rw [UInt64.ofNat_add]; rfl] at call1
  have pre2 := extend pre1 call1 (x1 + y1 * 10)
  split at run2
  · rename_i skip
    have le : count.toNat ≤ k + 2 := (compare (k := k + 2) (by omega)).mp (by
      rw [UInt64.ofNat_add]; exact skip)
    obtain ⟨_, rfl⟩ := (pure_ok_iff _ _ _ _).mp run2
    rw [show min count.toNat (k + 4) = k + 2 by omega]
    exact pre2
  rename_i go2
  have g2 : k + 2 < count.toNat := by
    apply Nat.lt_of_not_ge
    intro le
    have ge := (compare (k := k + 2) (count := count) (by omega)).mpr le
    rw [UInt64.ofNat_add] at ge
    exact go2 ge
  simp only [bind_ok_iff, loadU64_ok_iff, storeU64_ok_iff] at run2
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, ⟨⟩, _, call2, x2, _, ⟨_, rfl⟩, y2, _,
    ⟨_, rfl⟩, _, _, rfl, run3⟩ := run2
  rw [show cursor input k + 2 * marketStride = cursor input (k + 2) by
        simp only [cursor, Nat.add_mul, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show crossSlot input accs k + 192 = crossSlot input accs (k + 2) by
        simp only [crossSlot, Nat.mul_add, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show UInt64.ofNat k + 2 = UInt64.ofNat (k + 2) by rw [UInt64.ofNat_add]; rfl] at call2
  have pre3 := extend pre2 call2 (x2 + y2 * 10)
  split at run3
  · rename_i skip
    have le : count.toNat ≤ k + 3 := (compare (k := k + 3) (by omega)).mp (by
      rw [UInt64.ofNat_add]; exact skip)
    obtain ⟨_, rfl⟩ := (pure_ok_iff _ _ _ _).mp run3
    rw [show min count.toNat (k + 4) = k + 3 by omega]
    exact pre3
  rename_i go3
  have g3 : k + 3 < count.toNat := by
    apply Nat.lt_of_not_ge
    intro le
    have ge := (compare (k := k + 3) (count := count) (by omega)).mpr le
    rw [UInt64.ofNat_add] at ge
    exact go3 ge
  simp only [bind_ok_iff, loadU64_ok_iff, storeU64_ok_iff] at run3
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, ⟨⟩, _, call3, x3, _, ⟨_, rfl⟩, y3, _,
    ⟨_, rfl⟩, rfl⟩ := run3
  rw [show cursor input k + 3 * marketStride = cursor input (k + 3) by
        simp only [cursor, Nat.add_mul, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show crossSlot input accs k + 288 = crossSlot input accs (k + 3) by
        simp only [crossSlot, Nat.mul_add, UInt64.ofNat_add, UInt64.add_assoc]; rfl,
      show UInt64.ofNat k + 3 = UInt64.ofNat (k + 3) by rw [UInt64.ofNat_add]; rfl] at call3
  rw [show min count.toNat (k + 4) = k + 4 by omega]
  exact extend pre3 call3 _

/-- Successful execution of the actual unrolled collector visits precisely
the occupied slots. Its initial addresses, count and scratch separation are
premises. No per-market call or intermediate header is assumed. -/
theorem result {count amount : UInt64}
    (limit : count.toNat ≤ 16) (size : accs.length = 9 + 3 * count.toNat)
    (valid : ValidSerializedInput s input accs 16)
    (hm : 2 < accs.length) (margin : (accs[2]'hm).isDup = false ∧ (accs[2]'hm).dataLen = 1698)
    (start : AccountView.nextCursor (accPtr input accs 8) s = .ok (input + portfolioStart) s)
    (below : (ctx + 40).toNat + 8 ≤ input.toNat)
    (run : collect ctx (input + portfolioStart) (AccountView.dataPtr (accPtr input accs 2) + 154)
      count s = .ok amount t) :
    ValidSerializedInput t input accs 16 ∧
    cursor input count.toNat = afterAccsPtr input accs ∧
    (∀ i, i < count.toNat →
      cursor input i = accPtr input accs (index i) ∧
      second (cursor input i) = accPtr input accs (index i + 1) ∧
      third (cursor input i) = accPtr input accs (index i + 2)) ∧
    ∃ states, states 0 = s ∧ states count.toNat = t ∧
      Series input ctx accs count.toNat states := by
  simp only [collect, bind_ok_iff, loadU64_ok_iff] at run
  obtain ⟨⟨⟩, _, a, ⟨⟩, u8, b, ⟨⟩, u12, c, ⟨⟩, u16, d, _, rfl⟩ := run
  have zero : Prefix input ctx accs s (min count.toNat 0) s :=
    ⟨fun _ => s, rfl, rfl, by intro j lt; omega⟩
  have base : cursor input 0 = input + portfolioStart := by simp [cursor]
  rw [← base] at a
  have p4 := batch (k := 0) (count := count) (by decide) zero a
  have p8 := batch (k := 4) (count := count) (by decide) p4 (u := u8) (by
    simp only [cursor, crossSlot, UInt64.add_assoc] at b ⊢
    exact b)
  have p12 := batch (k := 8) (count := count) (by decide) p8 (u := u12) (by
    simp only [cursor, crossSlot, UInt64.add_assoc] at c ⊢
    exact c)
  have p16 := batch (k := 12) (count := count) (by decide) p12 (u := t) (by
    simp only [cursor, crossSlot, UInt64.add_assoc] at d ⊢
    exact d)
  rw [show min count.toNat (12 + 4) = count.toNat by omega] at p16
  obtain ⟨states, init, fin, steps⟩ := p16
  have series : Series input ctx accs count.toNat states :=
    ⟨limit, size, by rwa [init], hm, margin, by rwa [init], below, steps⟩
  have headers := (preserved series count.toNat (Nat.le_refl _)).1
  rw [fin] at headers
  have addrs := portfolio (Pilot.CustodyFrame.trace series)
  exact ⟨headers, addrs.2.1, addrs.2.2, states, init, fin, series⟩

end Pilot.CustodyCollect

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.CustodyCollect."
