import TickStore

namespace Program.TickPost
open LeanSVM LeanSVM.Verify Venue WideMemory TickCell TickInspect GovernInput
open TickPatch TickStore TickDelta TickCounter
open FundSigned (representable)

/-! The page is rechecked after each mutation. Only arrivals apply
the configured quantity cap. -/
def ceiling (cap : Option Ptr) (n : Nat) := ∀ k, cap = some k → n ≤ k.toNat

def finish (p m whole : Ptr) (cap : Option Ptr) : SolanaM Unit := do
  Tick.consistent p m
  Tick.backed p whole
  let n ← Tick.envelope p
  match cap with
  | none => return ()
  | some k => SolanaM.require (n ≤ k) 6024

theorem last (s u : SvmState) (n : Ptr) (cap : Option Ptr) :
    (match cap with
    | none => pure ()
    | some k => SolanaM.require (n ≤ k) 6024 : SolanaM Unit) s = .ok () u ↔
      ceiling cap n.toNat ∧ u = s := by
  cases cap
  · simp [ceiling,pure_ok_iff]
  · simp [ceiling,require_ok_iff,UInt64.le_iff_toNat_le]

theorem checked {s : SvmState} {p : Ptr} (room : Room s p 112) (m w : Ptr) (cap : Option Ptr) :
    ∃ t, Frame s t 112 ∧ ∀ u, finish p m w cap s = .ok () u ↔
      valid (cell s p w) (signLot s m) ∧ ceiling cap (cell s p w).q.natAbs ∧ u = t := by
  obtain ⟨depth,above,top⟩ := room
  have first : Room s p 48 := ⟨by omega,above,top⟩
  obtain ⟨z,fr,debit⟩ := TickBacking.check first w
  have sp := fr.level
  obtain ⟨t,frame,limit⟩ := TickEnvelope.check (s := z) (p := p) ⟨by omega,by omega,top⟩ w
  have same := TickInspect.stable fr first w
  refine ⟨t,compose fr frame,?_⟩
  intro u
  constructor
  · intro op
    obtain ⟨⟨⟩,v,c,rest⟩ := (bind_ok_iff ..).mp op
    obtain ⟨h,dir,rfl⟩ := (TickCellGuard.consistent s v p m w).mp c
    obtain ⟨⟨⟩,y,d,step⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨b,rfl⟩ := (debit y).mp d
    obtain ⟨res,j,e,out⟩ := (bind_ok_iff ..).mp step
    obtain ⟨env,num,rfl⟩ := (limit res j).mp e
    rw [same] at env num
    obtain ⟨bound,rfl⟩ := (last _ _ _ _).mp out
    rw [num] at bound
    exact ⟨⟨h,dir,b,env⟩,bound,rfl⟩
  · rintro ⟨⟨h,dir,b,e⟩,bound,hu⟩
    subst u
    have max := (TickProof.envelope _).mp e
    let res := UInt64.ofNat (cell s p w).q.natAbs
    have num : res.toNat = (cell s p w).q.natAbs := by
      unfold res
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [finish,CollectSequence.bind ((TickCellGuard.consistent s s p m w).mpr ⟨h,dir,rfl⟩),
      CollectSequence.bind ((debit z).mpr ⟨b,rfl⟩),
      CollectSequence.bind ((limit res t).mpr ⟨by rw [same];exact e,by rw [same];exact num,rfl⟩)]
    exact (last t t res cap).mpr ⟨by rw [num];exact bound,rfl⟩

structure FitsCell (c : Venue.Tick.Cell) : Prop where
  qty : c.q.natAbs < 2^127
  weight : c.weight.natAbs < 2^127
  cash : 0 ≤ c.cash ∧ c.cash < 2^128

theorem decoded {s t : SvmState} {a w : Ptr} {i : Nat} {r : CashWire.Raw} {d : Venue.Tick.Cell}
    (writes : Writes s t a i r d) (fits : FitsCell d) (whole : (w.toNat : Int) = d.whole) :
    cell t (ptr a i) w = d := by
  have cash : (WideDivide.pack d.cash : Int) = d.cash := by
    rw [FundSigned.cast,Int.emod_eq_of_lt fits.cash.1 fits.cash.2]
  rw [cell,writes.count,writes.generation,writes.qty,writes.weight,writes.funds,
    representable _ fits.qty,representable _ fits.weight,cash,whole]

end Program.TickPost
