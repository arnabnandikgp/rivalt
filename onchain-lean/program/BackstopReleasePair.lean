import BackstopReleaseUpdate

namespace Program.BackstopReleasePair
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open LaneEndWire (set)
open LaneEndFrame (At)
open LaneEndCounter (fits next fail)
open StoreImage (Updated)
open LaneEndField (len same)
open CollectSequence (bind)
variable {x a b c : Ptr} {ma cap ip budget r r' : Raw} {i j : Nat} {op : SolanaM Unit}

open BackstopReleaseUpdate
open OwnerDual (Both)
open LaneEndSigns (wordNat)

def unassign (b c : Ptr) : SolanaM Unit := do
  let assigned ← loadU64 b 60
  let lots ← loadU64 c 78
  SolanaM.require (lots <= assigned) 6010
  storeU64 b 60 (assigned-lots)
  Owner.bump b 68

def returned (budget cap : Raw) :=
  set (set budget 60 8 (read budget.data 60 8 - read cap.data 78 8))
    68 8 (read budget.data 68 8 + 1)

theorem capacity (bi : BytesAt s b budget.data) (wide : 76 ≤ budget.data.length)
    (ci : BytesAt s c cap.data) (fit : 127 ≤ cap.data.length) :
    Result s b budget (returned budget cap) (unassign b c)
      (read cap.data 78 8 ≤ read budget.data 60 8 ∧ fits budget 68) := by
  let value := word budget 60-word cap 78
  have eq : word cap 78 ≤ word budget 60 ↔ read cap.data 78 8 ≤ read budget.data 60 8 := by
    rw [UInt64.le_iff_toNat_le,wordNat,wordNat]
  have getB : loadU64 b 60 s = .ok (word budget 60) s :=
    congrArg (fun u => SvmStep.ok u s) (OwnerRead.wordAt bi 60 (by omega))
  have getC : loadU64 c 78 s = .ok (word cap 78) s :=
    congrArg (fun u => SvmStep.ok u s) (OwnerRead.wordAt ci 78 (by omega))
  by_cases ok : read cap.data 78 8 ≤ read budget.data 60 8
  · have sameVal : value.toNat = read budget.data 60 8-read cap.data 78 8 := by
      rw [show value = word budget 60-word cap 78 by rfl,UInt64.toNat_sub_of_le _ _ (eq.mpr ok),
        wordNat,wordNat]
    have store := StoreImage.word bi 60 value (by omega)
    rw [write64,sameVal] at store
    have run : unassign b c s = (do storeU64 b 60 value;Owner.bump b 68) s := by
      rw [unassign,bind getB,bind getC,decide_eq_true (eq.mpr ok)];rfl
    rw [and_iff_right ok]
    unfold Result
    rw [run]
    exact revise (r':=set budget 60 8 (read budget.data 60 8-read cap.data 78 8))
      (first:=storeU64 b 60 value) rfl store (len (by omega)) (by omega) (same (by omega) (.inr (by decide)))
  · refine .inr ⟨mt And.left ok,s,?_,rfl⟩
    rw [unassign,bind getB,bind getC,decide_eq_false (mt eq.mp ok)];rfl

def Pair (s : SvmState) (a b : Ptr) (r x r' y : Raw) (op : SolanaM Unit) (ok : Prop) :=
  (ok ∧ ∃ t, op s = .ok () t ∧ Both s t a b r'.data y.data ∧
    r'.data.length = r.data.length ∧ y.data.length = x.data.length) ∨
  (¬ok ∧ ∃ t, op s = .err 6010 t ∧ traceOf t = traceOf s)

theorem combine {x y : Raw} {step : SolanaM Unit} {P Q : Prop}
    (im : Both s s a b r.data x.data) (first : Result s a r r' op P)
    (second : ∀ t, BytesAt t b x.data → Result t b x y step Q) :
    Pair s a b r x r' y (op >>= fun _ => step) (P ∧ Q) := by
  rcases first with ⟨ok,t,one,out,sz⟩|⟨no,t,err,quiet⟩
  · have mid := OwnerDual.leftStep im out sz
    rcases second t mid.right with ⟨yes,u,two,post,l⟩|⟨no,u,err,quiet⟩
    · exact .inl ⟨⟨ok,yes⟩,u,(bind one _).trans two,OwnerDual.rightStep mid post l,sz,l⟩
    · exact .inr ⟨mt And.right no,u,(bind one _).trans err,quiet.trans mid.quiet⟩
  · exact .inr ⟨mt And.left no,t,fail err _,quiet⟩

def allowance (b c : Ptr) : SolanaM Unit := do
  unassign b c
  flag c 118 119 0

def retire (m p : Ptr) : SolanaM Unit := do
  reduceChildren m
  flag p 44 129 1

theorem parts (m c p b : Ptr) :
    BackstopRelease.close m c p b = (allowance b c >>= fun _ => retire m p) := by
  simp only [allowance,retire,unassign,flag,reduceChildren,GovernRole.assoc]
  rfl

theorem reversal {r x : Raw} (h : Both s s a b r.data x.data) :
    Both s s b a x.data r.data :=
  ⟨h.right,h.left,fun j u v => h.sep j v u,fun _ _ _ => rfl,rfl⟩

def capOut (cap : Raw) := set (set cap 118 1 0) 119 8 (read cap.data 119 8+1)
def posOut (ip : Raw) := set (set ip 44 1 1) 129 8 (read ip.data 129 8+1)

theorem first (im : Both s s c b cap.data budget.data)
    (wide : 76 ≤ budget.data.length) (fit : 127 ≤ cap.data.length) :
    Pair s b c budget cap (returned budget cap) (capOut cap) (allowance b c)
      ((read cap.data 78 8 ≤ read budget.data 60 8 ∧ fits budget 68) ∧ fits cap 119) :=
  combine (reversal im) (capacity im.right wide im.left fit)
    (fun _ h => flagged (r:=cap) (i:=118) (j:=119) h 0 (by decide) fit)

theorem second (im : Both s s a p ma.data ip.data)
    (wide : 109 ≤ ma.data.length) (fit : 137 ≤ ip.data.length) :
    Pair s a p ma ip (fewer ma) (posOut ip) (retire a p)
      ((0 < read ma.data 99 2 ∧ fits ma 101) ∧ fits ip 129) :=
  combine im (children im.left wide)
    (fun _ h => flagged (r:=ip) (i:=44) (j:=129) h 1 (by decide) fit)

end Program.BackstopReleasePair
