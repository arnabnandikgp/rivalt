import CancelWalkVisit

namespace Program.CancelWalkPrefix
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

open CancelWalkVisit (Allowed Result)
open CancelWalkFlags (disorder)
variable {base : SvmState} {amount : Ptr}

def rows (b : Book) (n : Nat) := (List.range n).filterMap (CollectRows.load b)

def used (b : Book) : Nat → List Key
  | 0 => []
  | i+1 => marks b i (used b i)

def broken (b : Book) : Nat → Bool
  | 0 => false
  | i+1 => broken b i || disorder b i

def Ready (b : Book) (n : Nat) := ∀ i < n, Allowed b i

structure Built (b : Book) (base : SvmState) (cash n : Nat) (s : SvmState) : Prop where
  ready : Ready b n
  current : State b s (used b n) cash (rows b n) (broken b n)
  frame : Effect b base s (240*n)
  valid : ∀ x ∈ rows b n, sound x = true

theorem shorter (le : i ≤ n) (h : Ready b n) : Ready b i :=
  fun k lt => h k (Nat.lt_of_lt_of_le lt le)

theorem extend (old : Ready b i) (last : Allowed b i) : Ready b (i+1) := by
  intro k lt
  by_cases eq : k = i
  · exact eq.symm ▸ last
  · exact old _ (by omega)

theorem length (b : Book) (i : Nat) : (rows b i).length ≤ i :=
  Nat.le_trans (List.length_filterMap_le _ _) (Nat.le_of_eq List.length_range)

theorem append (before : Built b base cash i s) (ok : Allowed b i)
    (out : Result b i s (used b i) cash (rows b i) (broken b i) t) :
    Built b base cash (i+1) t := by
  obtain ⟨risk,quote,post,fr⟩ := out
  have eq : rows b (i+1) = rows b i ++ [CollectRates.row b.m risk i] := by
    simp [rows,List.range_succ,quote.selected]
  refine ⟨extend before.ready ok,?_,?_,?_⟩
  · rw [used,broken,eq];exact post
  · rw [Nat.mul_succ];exact before.frame.follow fr
  · intro x mem
    rw [eq,List.mem_append,List.mem_singleton] at mem
    rcases mem with old | rfl
    · exact before.valid x old
    · exact PlacementCrossPosition.sound quote ok.2

structure Initial (b : Book) (base : SvmState) (n : Nat) : Prop where
  site : CollectSite.Site base b.ctx b.p b.e b.c b.m b.xs []
  zero : base.readU64 (b.ctx+16) = 0
  cap : n ≤ 16
  high : b.ctx.toNat+256 ≤ 0x400000000
  space : 240*n ≤ base.stackSp.toNat
  mapping : ∀ i < n, ∀ cash s, Built b base cash i s → Mapped b s i

theorem start (h : Initial b base n) (amount : Ptr) :
    ∃ s, (do storeU64 b.ctx 80 0; CancelKeeperTotals.start (b.ctx+160) amount) base = .ok () s ∧
      Built b base amount.toNat 0 s := by
  have hi := h.high
  have p := pos hi
  let t := base.writeU64 (b.ctx+80) 0
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have c : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have keep (j : Ptr) (ex : j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+88 ≤ j.toNat) :
      t.mem j = base.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have fr : Effect b base t 0 := ⟨Nat.le_refl _,Nat.le_refl _,fun j ge => keep j (by omega),rfl⟩
  have ord : t.readU64 (b.ctx+16) = base.readU64 (b.ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => keep j (by omega))
  have site := CancelWalkFrame.preserve h.site hi fr (fun j _ _ _ ex => keep j ex)
  obtain ⟨s,op,frame,out⟩ := CancelKeeperBalance.reset t
    (show PlacementArea.Space (b.ctx+160) by unfold PlacementArea.Space;omega) amount
  obtain ⟨view,order,last⟩ := CancelWalkFlags.update site hi frame
    (show (t.readU64 (b.ctx+16) != 0) = false by simp [ord,h.zero])
  have seen : s.readU64 (b.ctx+80) = t.readU64 (b.ctx+80) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => frame.keep j (by omega))
  refine ⟨s,?_,fun i lt => by omega,⟨view,out,order,?_⟩,fr.follow last,by simp [rows]⟩
  · exact (bind_ok_iff ..).mpr ⟨(),t,rfl,op⟩
  · rw [seen];unfold t;rw [SvmState.readU64_writeU64_same];rfl

theorem step (h : Initial b base n) (cap : i < n) (before : Built b base cash i s) :
    FundSpec.Spec s (CancelKeeperWalk.visit b.ctx b.p (ordinal i))
      (Ready b (i+1)) (Built b base cash (i+1)) := by
  have := h.cap
  have := h.space
  have := before.frame.cost
  have := length b i
  have op := CancelWalkVisit.checked before.current h.high (by omega) before.valid
    (by omega) (show i < 16 by omega) (h.mapping i cap cash s before)
  exact op.map ⟨fun next => next i (by omega),extend before.ready⟩ (fun _ => append before)

end Program.CancelWalkPrefix
