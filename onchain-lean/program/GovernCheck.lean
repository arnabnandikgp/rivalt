import GovernInput

namespace Program.GovernCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput

/-! Composition of successful governance checks and their exact stack
effects. Every successful path must preserve the entire caller input. -/

structure Spec (s : SvmState) (step : SvmStep Unit) (used : Nat) (P : Prop) : Prop where
  iff : GovernProof.Success step ↔ P
  frame : ∀ t, step = .ok () t → Frame s t used

theorem combine {s : SvmState} {f g : SolanaM Unit} {a b : Nat} {P Q : Prop}
    (first : Spec s (f s) a P)
    (second : ∀ t, f s = .ok () t → Frame s t a → Spec t (g t) b Q) :
    Spec s ((f >>= fun _ => g) s) (a+b) (P ∧ Q) := by
  constructor
  · constructor
    · rintro ⟨u,ok⟩
      obtain ⟨⟨⟩,t,one,two⟩ := (bind_ok_iff ..).mp ok
      exact ⟨first.iff.mp ⟨_,one⟩,(second t one (first.frame _ one)).iff.mp ⟨_,two⟩⟩
    · rintro ⟨p,q⟩
      obtain ⟨t,one⟩ := first.iff.mpr p
      obtain ⟨u,two⟩ := (second t one (first.frame t one)).iff.mpr q
      exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,one,two⟩⟩
  · intro u ok
    obtain ⟨⟨⟩,t,one,two⟩ := (bind_ok_iff ..).mp ok
    have x := first.frame t one
    exact compose x ((second t one x).frame u two)

theorem before {s : SvmState} {f g : SolanaM Unit} {a : Nat} {P Q : Prop}
    (guard : ∀ t, f s = .ok () t ↔ P ∧ t = s) (rest : Spec s (g s) a Q) :
    Spec s ((f >>= fun _ => g) s) a (P ∧ Q) := by
  constructor
  · simp only [GovernProof.Success,bind_ok_iff,OwnerContext.one,guard]
    constructor
    · rintro ⟨u,t,⟨p,rfl⟩,ok⟩
      exact ⟨p,rest.iff.mp ⟨u,ok⟩⟩
    · rintro ⟨p,q⟩
      obtain ⟨u,ok⟩ := rest.iff.mpr q
      exact ⟨u,s,⟨p,rfl⟩,ok⟩
  · intro u ok
    obtain ⟨⟨⟩,t,one,two⟩ := (bind_ok_iff ..).mp ok
    have h := ((guard t).mp one).2
    subst t
    exact rest.frame _ two

theorem asSpec {s : SvmState} {f : SolanaM Unit} {P : Prop}
    (guard : ∀ t, f s = .ok () t ↔ P ∧ t = s) :
    Spec s (f s) 0 P := by
  constructor
  · simp [GovernProof.Success,guard]
  · intro t h
    obtain ⟨_,rfl⟩ := (guard t).mp h
    exact ⟨rfl,fun _ _ => rfl,rfl⟩

theorem change {s : SvmState} {step : SvmStep Unit} {n : Nat} {P Q : Prop}
    (h : Spec s step n P) (eq : P ↔ Q) : Spec s step n Q :=
  ⟨h.iff.trans eq,h.frame⟩

def target (t : SvmState) (buf count pid off : Ptr) : Option Key :=
  Address.result (createProgramAddress buf count pid (buf+off) t) (buf+off)

def Derives (e : Env) (a : Raw) (seeds : List Bytes) (result : Option Key) : Prop :=
  (e.derive seeds = some (a.account.key,byte a 9) ↔ result = some a.account.key)

theorem address {s t : SvmState} {buf count pid off acc : Ptr} {used : Nat} {a : Raw}
    {e : Env} {seeds : List Bytes} (im : Image s acc a) (pre : Below s t buf)
    (room : buf.toNat + off.toNat + 32 ≤ s.stackSp.toNat)
    (size : buf.toNat + used = s.stackSp.toNat)
    (silent : traceOf t = traceOf s)
    (bound : Derives e a seeds (target t buf count pid off)) :
    Spec s (Govern.checkAddress acc pid buf count (buf+off) t) used
      (e.derive seeds = some (a.account.key,byte a 9)) := by
  refine ⟨(lookup pre im room).trans bound.symm,?_⟩
  intro u ok
  obtain ⟨frame,quiet⟩ := kept pre room silent ok
  exact ⟨by rw [frame.sp,size],frame.keep,quiet⟩

end Program.GovernCheck
