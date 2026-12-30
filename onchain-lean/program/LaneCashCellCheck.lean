import LaneCashRemainder

namespace Program.LaneCashCellCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open LaneCashRemainder (valid)
open TickCell (Room cell)
variable {s t u v : SvmState} {p m : Ptr} {c : Venue.Tick.Cell}

def run (p m : Ptr) : SolanaM Unit := do
  Tick.consistent p m
  let _ ← Tick.envelope p
  return ()

theorem silent (p m : Ptr) : BankTrace.Silent (run p m) :=
  BankTrace.bind (LaneCashCellTrace.consistent p m) (fun _ =>
    BankTrace.bind (LaneCashCellTrace.envelope p) (fun _ _ => rfl))

theorem checked (room : Room s p 64) (m : Ptr) :
    ∃ t, Frame s t 64 ∧ ∀ u, run p m s = .ok () u ↔
      valid (cell s p 0) (TickInspect.signLot s m) ∧ u = t := by
  obtain ⟨t,fr,check⟩ := TickEnvelope.check room 0
  refine ⟨t,fr,?_⟩
  intro u
  rw [run,bind_ok_iff]
  constructor
  · rintro ⟨⟨⟩,v,op,rest⟩
    obtain ⟨c,dir,rfl⟩ := (TickCellGuard.consistent s v p m 0).mp op
    rw [bind_ok_iff] at rest
    obtain ⟨n,v,step,done⟩ := rest
    obtain ⟨lim,_,rfl⟩ := (check n v).mp step
    exact ⟨⟨c,dir,lim⟩,((pure_ok_iff ..).mp done).2⟩
  · rintro ⟨⟨c,dir,lim⟩,rfl⟩
    have bound := (TickProof.envelope _).mp lim
    have small : (cell s p 0).q.natAbs < 2^64 := by omega
    have n : (UInt64.ofNat (cell s p 0).q.natAbs).toNat = (cell s p 0).q.natAbs :=
      Nat.mod_eq_of_lt small
    exact ⟨(),s,(TickCellGuard.consistent s s p m 0).mpr ⟨c,dir,rfl⟩,
      (bind_ok_iff ..).mpr ⟨_,_,(check _ _).mpr ⟨lim,n,rfl⟩,rfl⟩⟩

end Program.LaneCashCellCheck
