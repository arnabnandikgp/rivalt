import Rivalt.Cash

/-! Cash stage after any required collections and portfolio checks. Inputs are
decoded balances. The vault output is the expected balance after transfer. -/
namespace Venue.Custody
open Rivalt

structure State where
  cash : UInt64
  active : UInt64
  fees : UInt64
  settlement : UInt64
  vault : UInt64

def limit : UInt64 := 1000000000000000
def largest : UInt64 := 18446744073709551615

def total (s : State) : UInt64 := s.active + s.fees + s.settlement

/-- Check each term against remaining capacity before evaluating the sum. -/
def backed (s : State) : Bool :=
  s.cash ≤ s.active && s.active ≤ limit && s.fees ≤ limit - s.active &&
  s.settlement ≤ limit - s.active - s.fees && total s ≤ s.vault

def plan (s : State) (n : UInt64) (withdraw : Bool) : Option State :=
  if backed s && n != 0 then
    if withdraw then
      if n ≤ s.cash then
        some { s with cash := s.cash - n, active := s.active - n, vault := s.vault - n }
      else none
    else
      if n ≤ limit - total s && n ≤ largest - s.vault then
        some { s with cash := s.cash + n, active := s.active + n, vault := s.vault + n }
      else none
  else none

/-- Widen before combining disjoint allocations, even for invalid inputs. -/
def project (s : State) : Cash.Shard :=
  ⟨s.cash.toNat, s.active.toNat, (s.fees.toNat : Int) + s.settlement.toNat, s.vault.toNat⟩

def delta (n : UInt64) (withdraw : Bool) : Int :=
  if withdraw then -(n.toNat : Int) else n.toNat

theorem exactTotal (s : State)
    (h : s.active.toNat + s.fees.toNat + s.settlement.toNat ≤ limit.toNat) :
    (total s).toNat = s.active.toNat + s.fees.toNat + s.settlement.toNat := by
  change _ ≤ 1000000000000000 at h
  unfold total
  rw [UInt64.toNat_add, UInt64.toNat_add, Nat.mod_eq_of_lt (by omega :
    s.active.toNat + s.fees.toNat < 2 ^ 64), Nat.mod_eq_of_lt (by omega)]

theorem backed_iff (s : State) : backed s = true ↔ Cash.ready (project s) := by
  have hl : limit.toNat = 1000000000000000 := rfl
  have hv := s.vault.toNat_lt
  simp only [backed, Bool.and_eq_true, decide_eq_true_eq, Cash.ready, project,
    Cash.cap, Cash.max64, Pilot.cap, Pilot.max64]
  constructor
  · rintro ⟨⟨⟨⟨hc, ha⟩, hf⟩, hp⟩, ht⟩
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hf,
      UInt64.toNat_sub_of_le _ _ ha] at hp
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ ha] at hf
    rw [UInt64.le_iff_toNat_le] at ha hc
    rw [UInt64.le_iff_toNat_le, exactTotal s (by omega)] at ht
    omega
  · intro h
    have ha : s.active ≤ limit := by rw [UInt64.le_iff_toNat_le]; omega
    have hf : s.fees ≤ limit - s.active := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ ha]
      omega
    refine ⟨⟨⟨⟨?_, ha⟩, hf⟩, ?_⟩, ?_⟩
    · rw [UInt64.le_iff_toNat_le]
      omega
    · rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hf,
        UInt64.toNat_sub_of_le _ _ ha]
      omega
    · rw [UInt64.le_iff_toNat_le, exactTotal s (by omega)]
      omega

/-- For every input, including unbacked and out-of-range shards, the executable
word operations give precisely the result of the unbounded cash model. -/
theorem plan_refines (s : State) (n : UInt64) (w : Bool) :
    (plan s n w).map project = Cash.move (project s) (delta n w) := by
  by_cases h : Cash.ready (project s)
  · by_cases hz : n = 0
    · cases w <;> simp [plan, hz, Cash.move, delta]
    have hn : n.toNat ≠ 0 := fun h0 => hz (UInt64.toNat_inj.mp h0)
    have gate : (backed s && n != 0) = true := by
      rw [Bool.and_eq_true, bne_iff_ne]
      exact ⟨(backed_iff s).mpr h, hz⟩
    have hl : limit.toNat = 1000000000000000 := rfl
    have hm : largest.toNat = 18446744073709551615 := rfl
    simp only [plan, gate, ite_true, Cash.move, h, true_and]
    simp only [Cash.ready, project, Cash.cap, Cash.max64, Pilot.cap, Pilot.max64] at h
    cases w
    · have ht := exactTotal s (by omega)
      have htl : total s ≤ limit := by rw [UInt64.le_iff_toNat_le]; omega
      have hv : s.vault ≤ largest := by
        rw [UInt64.le_iff_toNat_le]
        have := s.vault.toNat_lt
        omega
      simp only [Bool.false_eq_true, ite_false, delta, Bool.and_eq_true, decide_eq_true_eq,
        UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ htl,
        UInt64.toNat_sub_of_le _ _ hv, ht, project, Cash.cap, Cash.max64,
        Pilot.cap, Pilot.max64]
      split
      · split
        case isFalse => omega
        simp only [Option.map_some, project, UInt64.toNat_add]
        rw [Nat.mod_eq_of_lt (by omega : s.cash.toNat + n.toNat < 2 ^ 64),
          Nat.mod_eq_of_lt (by omega : s.active.toNat + n.toNat < 2 ^ 64),
          Nat.mod_eq_of_lt (by omega : s.vault.toNat + n.toNat < 2 ^ 64)]
        simp
      · split
        · omega
        · rfl
    · simp only [ite_true, UInt64.le_iff_toNat_le, delta, project, Cash.cap, Cash.max64,
        Pilot.cap, Pilot.max64]
      split
      · rename_i hnCash
        have hc := UInt64.le_iff_toNat_le.mpr hnCash
        have ha : n ≤ s.active := UInt64.le_iff_toNat_le.mpr (by omega)
        have hv : n ≤ s.vault := UInt64.le_iff_toNat_le.mpr (by omega)
        split
        case isFalse => omega
        simp only [Option.map_some, project, UInt64.toNat_sub_of_le _ _ hc,
          UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hv,
          Option.some.injEq, Cash.Shard.mk.injEq, true_and]
        omega
      · split
        · omega
        · rfl
  · simp [plan, backed_iff, Cash.move, h]

/-- The model only sees the sum. Neither allocation may move individually. -/
theorem unchanged {s t : State} {n : UInt64} {w : Bool} (h : plan s n w = some t) :
    t.fees = s.fees ∧ t.settlement = s.settlement := by
  unfold plan at h
  split at h
  · split at h <;> split at h <;> cases h <;> exact ⟨rfl, rfl⟩
  · contradiction

theorem plan_iff {s t : State} {n : UInt64} {w : Bool} :
    plan s n w = some t ↔
      Cash.move (project s) (delta n w) = some (project t) ∧
      t.fees = s.fees ∧ t.settlement = s.settlement := by
  rw [← plan_refines]
  constructor
  · intro h
    exact ⟨by rw [h]; rfl, unchanged h⟩
  · rintro ⟨hp, hf, hs⟩
    obtain ⟨u, hu, he⟩ := Option.map_eq_some_iff.mp hp
    obtain ⟨uf, us⟩ := unchanged hu
    have eq : u = t := by
      cases u
      cases t
      simp only [project, Cash.Shard.mk.injEq, Int.ofNat_inj, UInt64.toNat_inj] at he
      simp only [State.mk.injEq]
      exact ⟨he.1, he.2.1, uf.trans hf.symm, us.trans hs.symm, he.2.2.2⟩
    exact eq ▸ hu

/-- Reversibility of this isolated cash calculation gives no permission to
withdraw. The caller must check each new portfolio and request. -/
theorem roundTrip {s t : State} {n : UInt64} {w : Bool} (h : plan s n w = some t) :
    backed t = true ∧ plan t n (!w) = some s := by
  obtain ⟨hm, hf, hs⟩ := plan_iff.mp h
  obtain ⟨hr, _, _, _, reverse⟩ := Cash.externalCash hm
  refine ⟨(backed_iff t).mpr hr, plan_iff.mpr ⟨?_, hf.symm, hs.symm⟩⟩
  rw [show delta n (!w) = -delta n w by cases w <;> simp [delta]]
  exact reverse

/-- Connect a successful plan to the one-market journal. This assumes the
book and decoded inputs agree on the two balances being changed. -/
theorem journal {s t : State} {n : UInt64} {w : Bool} (h : plan s n w = some t)
    (b : Book) (ha : b.funds.active = s.active.toNat) (hv : b.funds.vault = s.vault.toNat) :
    Commit b { b with funds := { b.funds with active := t.active.toNat, vault := t.vault.toNat } } :=
  Cash.projected (plan_iff.mp h).1 b ha hv

end Venue.Custody
