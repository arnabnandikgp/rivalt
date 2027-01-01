import AdlPermitMembership

namespace Program.AdlPermitWitnessed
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
open AdlPermitMembership (path individual)
variable {rest : List Row}

abbrev Ready (s : SvmState) (pid a : Ptr) (rt : Runtime) (rest : List Row) :=
  s.stackSp.toNat ≤ a.toNat ∧
    ∀ u, rest = [u] → s.mem a = ABI.nonDupMarker → Page s pid a rt u.raw

theorem later (h : Ready s pid a rt rest) (fr : Frame s t n) : Ready t pid a rt rest := by
  have := fr.level
  have := h.1
  exact ⟨by omega,fun u eq marker => (h.2 u eq ((fr.keep a h.1).symm.trans marker)).later fr⟩

abbrev Service (s : SvmState) (pid p l r a : Ptr) (rt : Runtime)
    (ip layout rec : Raw) (rest : List Row) :=
  ∀ u, rest = [u] → s.mem a = ABI.nonDupMarker →
    AdlPermitIndexed.Service s pid p l r rt ip layout rec

abbrev Exact (s : SvmState) (a : Ptr) (rest : List Row) :=
  rest = [] ∨ s.mem a = ABI.nonDupMarker

def cost (rest : List Row) := if rest.isEmpty then 0 else 440

theorem checked (h : Data s p l r ip layout rec) (room : 440 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0)
    (acc : Ready s pid a rt rest) (svc : Service s pid p l r a rt ip layout rec rest)
    (small : rest.length < 2^64) :
    Spec s (AdlPermitWitness.membership pid a (UInt64.ofNat rest.length) p l r s) (cost rest)
      (aligned rec layout ∧ Exact s a rest ∧ witnessed rt ip layout rec rest = true) := by
  have frame (t : SvmState) (op : AdlPermitWitness.membership pid a (UInt64.ofNat rest.length) p l r s =
      .ok () t) : Frame s t (cost rest) ∧ aligned rec layout ∧ Exact s a rest ∧
      witnessed rt ip layout rec rest = true := by
    obtain ⟨align,choice⟩ := (path h).mp op
    have n : (UInt64.ofNat rest.length).toNat = rest.length := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small]
    rcases choice with ⟨ind,zero,rfl⟩|⟨_,no,one,run⟩
    · rw [zero,UInt64.toNat_zero] at n
      have z := List.eq_nil_of_length_eq_zero n.symm
      subst rest
      exact ⟨⟨rfl,fun _ _ => rfl,rfl⟩,align,.inl rfl,decide_eq_true ind⟩
    · rw [one,UInt64.toNat_one] at n
      obtain ⟨u,rfl⟩ := List.length_eq_one_iff.mp n.symm
      have marker := AdlPermitMembership.alias h room ok active no acc.1 run
      have idx := AdlPermitIndexed.checked h room ok active no (acc.2 u rfl marker) (svc u rfl marker)
      exact ⟨idx.frame _ run,align,.inr marker,decide_eq_true ⟨no,idx.iff.mp ⟨t,run⟩⟩⟩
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
      simp only [witnessed,decide_eq_true_eq] at yes
      obtain ⟨no,proof⟩ := yes
      have idx := AdlPermitIndexed.checked h room ok active no (acc.2 u rfl marker) (svc u rfl marker)
      obtain ⟨t,op⟩ := idx.iff.mpr proof
      have kind := proof.1.2.2.2.2.1
      exact ⟨t,(path h).mpr ⟨align,.inr ⟨by rw [kind];decide,no,rfl,op⟩⟩⟩

end Program.AdlPermitWitnessed
