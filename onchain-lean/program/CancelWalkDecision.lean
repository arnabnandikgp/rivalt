import CancelWalkGroups
import PlacementVisits

namespace Program.CancelWalkDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}
open CancelWalkFrame (Effect State)

open CancelWalkPrefix (rows used broken Ready Built Initial)
open CancelKeeperGate (valid)
open CancelKeeperRow (assess)
open CancelHealth (breach)
variable {base : SvmState} {amount count total size : Ptr} {done : Bool}

theorem ordered :
    broken b n = false ↔ ∀ i < n, Ordered b i := by
  induction n with
  | zero => simp [broken]
  | succ n ih =>
    rw [broken,Bool.or_eq_false_iff,ih,CancelWalkFlags.ordered]
    constructor
    · rintro ⟨prev,last⟩ i lt
      by_cases eq : i = n
      · exact eq.symm ▸ last
      · exact prev i (by omega)
    · exact fun all => ⟨fun i lt => all i (by omega),all n (by omega)⟩

theorem exactRows (h : Ready b n) :
    CollectRows.Parsed b n (rows b n) ∧ (rows b n).length = n := by
  induction n with
  | zero => simp [CollectRows.Parsed,rows]
  | succ n ih =>
    obtain ⟨risk,ok⟩ := (h n (by omega)).1
    obtain ⟨before,len⟩ := ih (CancelWalkPrefix.shorter (by omega) h)
    have eq : rows b (n+1) = rows b n ++ [CollectRates.row b.m risk n] := by
      simp [rows,List.range_succ,ok.selected]
    exact ⟨(CollectRows.parsed ..).mpr ⟨_,_,before,ok.selected,eq⟩,by simp [eq,len]⟩

def healthyInputs (b : Book) (n : Nat) (amount total : Ptr) :=
  amount.toNat ≤ 10^15 ∧ total.toNat ≤ amount.toNat ∧ ∀ i < n, Ordered b i

def eligible (b : Book) (n : Nat) (amount total : Ptr) :=
  healthyInputs b n amount total ∧ breach amount.toNat (rows b n)

def evaluate (ctx amount total size : Ptr) : SolanaM Bool := do
  assess (ctx+160) amount total ((← loadU64 ctx 16) == 0) ((← loadU64 ctx 80) != 0)
  return PlacementExtras.complete size (← loadU64 ctx 32)

def covers (b : Book) (n : Nat) := Cross.accountSet b.xs (used b n)

theorem exactMask (built : Built b base amount.toNat n s) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (num : size.toNat = b.xs.length) (fr : PlacementArea.Frame s t (b.ctx+160)) :
    PlacementExtras.complete size (t.readU64 (b.ctx+32)) = covers b n := by
  have v := built.current.site.view
  have p := pos hi
  have a : (b.ctx+32).toNat = b.ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have eq : t.readU64 (b.ctx+32) = s.readU64 (b.ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => fr.keep j (by omega))
  rw [eq,covers,Bool.eq_iff_iff,PlacementVisits.complete num v.cap v.tracked,Cross.exactSet,
    and_iff_right v.distinct]
  constructor
  · intro all k
    refine ⟨v.known k,?_⟩
    rintro ⟨x,mem,rfl⟩
    exact all _ mem
  · intro all x mem
    exact (all _).mpr ⟨x,mem,rfl⟩

variable (built : Built b base amount.toNat n s) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (cap : n ≤ 16) (num : size.toNat = b.xs.length)
include built hi cap num

theorem result :
    ((∃ t, evaluate b.ctx amount total size s = .ok done t) ↔
      eligible b n amount total ∧ done = covers b n) ∧
    (∀ t, evaluate b.ctx amount total size s = .ok done t → Effect b s t 0) := by
  have p := pos hi
  have room : PlacementArea.Space (b.ctx+160) := by unfold PlacementArea.Space;omega
  have len := Nat.le_trans (CancelWalkPrefix.length b n) cap
  have ord : ((s.readU64 (b.ctx+16) == 0) = true) ↔ ∀ i < n, Ordered b i := by
    rw [← ordered,← built.current.order];simp
  have yes : (∃ t, assess (b.ctx+160) amount total (s.readU64 (b.ctx+16) == 0)
      (exposed (rows b n)) s = .ok () t) ↔ eligible b n amount total := by
    rw [CancelKeeperGate.eligible room built.current.sums built.valid len,CancelKeeperGate.valid,ord]
    rfl
  have endStep (t : SvmState) :
      evaluate b.ctx amount total size s = .ok done t ↔
      assess (b.ctx+160) amount total (s.readU64 (b.ctx+16) == 0)
        (exposed (rows b n)) s = .ok () t ∧ done = covers b n := by
    rw [evaluate,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),built.current.seen,
      bind_ok_iff,OwnerContext.one]
    constructor
    · rintro ⟨v,step,tail⟩
      rw [bind (RouteRule.wordLoad ..),pure_ok_iff] at tail
      obtain ⟨rfl,rfl⟩ := tail
      have fr := (CancelKeeperGate.applied room built.current.sums built.valid len step).2.2
      exact ⟨step,exactMask built hi num fr⟩
    · rintro ⟨step,rfl⟩
      have fr := (CancelKeeperGate.applied room built.current.sums built.valid len step).2.2
      exact ⟨t,step,by rw [bind (RouteRule.wordLoad ..),exactMask built hi num fr];rfl⟩
  constructor
  · simp only [endStep,exists_and_right,yes]
  · intro t run
    have step := ((endStep t).mp run).1
    have f := (CancelKeeperGate.applied room built.current.sums built.valid len step).2.2
    exact ⟨by rw [f.level];exact Nat.le_refl _,by rw [f.level];exact Nat.le_refl _,
      fun j ge => f.keep j (by omega),f.quiet⟩

end Program.CancelWalkDecision
