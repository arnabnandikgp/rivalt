import DefaultPendingMembership
import AdlPermitWitnessed

namespace Program.DefaultPendingWitnessed
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open TickLocationImage (locationBytes)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
open AdlPermitExposure
open Venue.Release (leg)
variable {s t u v : SvmState} {pid r m a p l : Ptr} {rec raw ip layout : Raw}
    {rt : Runtime} {n : Nat}
open AdlPermitGuard (Data Approved)
open AdlPermitPageData (Page)
open DefaultPendingMembership (path offPage)
variable {rest : List Row}

open AdlPermitWitnessed (Ready Exact cost)

def prior (rt : Runtime) (ip l r : Raw) : List Row → Bool
  | [] => decide (offPage ip r)
  | [a] => let x := loc ip l
           decide ((leg ip).q ≠ 0 ∧ indexed r l x ∧ page rt r a.raw x ∧
             removable (TickCell.entry a.raw x.offset) (member ip) (word r 100).toNat)
  | _ => false

abbrev Service (s : SvmState) (pid p l r a : Ptr) (rt : Runtime)
    (ip layout rec : Raw) (rest : List Row) :=
  ∀ u, rest = [u] → s.mem a = ABI.nonDupMarker →
    DefaultPendingIndexed.Service s pid p l r rt ip layout rec

theorem checked (h : Data s p l r ip layout rec) (room : 440 ≤ s.stackSp.toNat)
    (ok : Approved ip)
    (acc : Ready s pid a rt rest) (svc : Service s pid p l r a rt ip layout rec rest)
    (small : rest.length < 2^64) :
    Spec s (DefaultPendingWitness.membership pid a (UInt64.ofNat rest.length) p l r s) (cost rest)
      (aligned rec layout ∧ Exact s a rest ∧ prior rt ip layout rec rest = true) := by
  have frame (t : SvmState) (op : DefaultPendingWitness.membership pid a (UInt64.ofNat rest.length) p l r s =
      .ok () t) : Frame s t (cost rest) ∧ aligned rec layout ∧ Exact s a rest ∧
      prior rt ip layout rec rest = true := by
    obtain ⟨align,choice⟩ := (path h).mp op
    have n : (UInt64.ofNat rest.length).toNat = rest.length := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small]
    rcases choice with ⟨ind,zero,rfl⟩|⟨_,active,one,run⟩
    · rw [zero,UInt64.toNat_zero] at n
      have z := List.eq_nil_of_length_eq_zero n.symm
      subst rest
      exact ⟨⟨rfl,fun _ _ => rfl,rfl⟩,align,.inl rfl,decide_eq_true ind⟩
    · rw [one,UInt64.toNat_one] at n
      obtain ⟨u,rfl⟩ := List.length_eq_one_iff.mp n.symm
      have marker := DefaultPendingMembership.alias h room ok active acc.1 run
      have idx := DefaultPendingIndexed.checked h room ok active (acc.2 u rfl marker) (svc u rfl marker)
      exact ⟨idx.frame _ run,align,.inr marker,decide_eq_true ⟨active,idx.iff.mp ⟨t,run⟩⟩⟩
  refine ⟨⟨fun ⟨_,op⟩ => (frame _ op).2,?_⟩,fun t op => (frame _ op).1⟩
  rintro ⟨align,fresh,yes⟩
  cases rest with
  | nil =>
    exact ⟨s,(path h).mpr ⟨align,.inl ⟨of_decide_eq_true yes,rfl,rfl⟩⟩⟩
  | cons u tail =>
    cases tail with
    | cons => contradiction
    | nil =>
      have marker := fresh.resolve_left (by simp)
      simp only [prior,decide_eq_true_eq] at yes
      obtain ⟨active,proof⟩ := yes
      have idx := DefaultPendingIndexed.checked h room ok active (acc.2 u rfl marker) (svc u rfl marker)
      obtain ⟨t,op⟩ := idx.iff.mpr proof
      have kind := proof.1.2.2.2.2.1
      exact ⟨t,(path h).mpr ⟨align,.inr ⟨by rw [kind];decide,active,rfl,op⟩⟩⟩

end Program.DefaultPendingWitnessed
