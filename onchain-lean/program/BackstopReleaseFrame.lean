import BackstopReleasePair

namespace Program.BackstopReleaseFrame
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
open BackstopReleaseRoute (Slots slots)
open BackstopReleasePair (first second allowance retire returned capOut posOut)
open BackstopReleaseUpdate (fewer)
open LaneEndFrame (At)
open LaneEndWire (set writeMargin writePos writeBudget)
open LaneEndFunding (credited drained Funded)
open LaneEndSerialize (emptyCash)
open LaneEndCarry (result)
open LaneEndCredit (Ledger pay)
open OwnerDual (Both)
open CollectSequence (bind)
variable {q : Slots} {ma ca ip bu : Raw} {paid : Ledger}

structure Layout (q : Slots) (f : Fixed) : Prop where
  ms : f.margin.raw.data.length = 1698
  ps : f.position.raw.data.length = 157
  cs : 127 ≤ f.capacity.raw.data.length
  bs : 76 ≤ f.budget.raw.data.length
  root : (keyPtr q.m).toNat + 32 ≤ (dataPtr q.m).toNat
  before : (dataPtr q.m).toNat + 1698 ≤ (keyPtr q.c).toNat
  cap : (keyPtr q.c).toNat + 32 ≤ (dataPtr q.c).toNat
  middle : (dataPtr q.c).toNat + f.capacity.raw.data.length ≤ (keyPtr q.p).toNat
  pos : (keyPtr q.p).toNat + 32 ≤ (dataPtr q.p).toNat
  after : (dataPtr q.p).toNat + 157 ≤ (dataPtr q.b).toNat

structure Data (s : SvmState) (q : Slots) (f : Fixed) (ma ca ip bu : Raw) : Prop where
  margin : At s (dataPtr q.m) 1698 ma
  capacity : At s (dataPtr q.c) f.capacity.raw.data.length ca
  position : At s (dataPtr q.p) 157 ip
  budget : At s (dataPtr q.b) f.budget.raw.data.length bu

def Outside (q : Slots) (f : Fixed) (j : Ptr) :=
  ¬ inSpanNat (dataPtr q.m) 1698 j ∧ ¬ inSpanNat (dataPtr q.c) f.capacity.raw.data.length j ∧
  ¬ inSpanNat (dataPtr q.p) 157 j ∧ ¬ inSpanNat (dataPtr q.b) f.budget.raw.data.length j

structure Effect (s t : SvmState) (q : Slots) (f : Fixed) (ma ca ip bu : Raw)
    : Prop extends Data t q f ma ca ip bu where
  unchanged : ∀ j, Outside q f j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

theorem preserve {a b p : Ptr} {x y : Bytes} {l : Nat} {r : Raw}
    (im : At s p l r) (step : Both s t a b x y)
    (apart : (p.toNat+l ≤ a.toNat ∨ a.toNat+x.length ≤ p.toNat) ∧
      (p.toNat+l ≤ b.toNat ∨ b.toNat+y.length ≤ p.toNat)) : At t p l r := by
  refine ⟨⟨im.image.fits,?_⟩,im.size⟩
  intro j lt
  have room := im.image.fits
  have h := im.size
  have eq : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [step.frame _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),im.image.data]

def Revised (f : Fixed) (ma ip : Raw) :=
    ((read f.capacity.raw.data 78 8 ≤ read f.budget.raw.data 60 8 ∧
    LaneEndCounter.fits f.budget.raw 68) ∧ LaneEndCounter.fits f.capacity.raw 119) ∧
    ((0 < read ma.data 99 2 ∧ LaneEndCounter.fits ma 101) ∧ LaneEndCounter.fits ip 129)

def close (q : Slots) := BackstopRelease.close (dataPtr q.m) (dataPtr q.c) (dataPtr q.p) (dataPtr q.b)

variable (loc : Layout q f) (im : Data s q f ma f.capacity.raw ip f.budget.raw)
include loc im

theorem update :
    (Revised f ma ip ∧ ∃ t, close q s = .ok () t ∧
      Effect s t q f (fewer ma) (capOut f.capacity.raw) (posOut ip)
        (returned f.budget.raw f.capacity.raw)) ∨
    (¬Revised f ma ip ∧ ∃ t, close q s = .err 6010 t ∧ traceOf t = traceOf s) := by
  have a := loc.before
  have b := loc.cap
  have c := loc.middle
  have d := loc.pos
  have e := loc.after
  have m := im.margin.size
  have p := im.position.size
  have start := OwnerDual.start im.capacity.image im.budget.image (by omega)
  simp only [close,BackstopReleasePair.parts]
  rcases first start loc.bs loc.cs with ⟨ok,v,commit,alloc,bl,cl⟩|⟨no,v,err,h⟩
  · have root := preserve im.margin alloc (by omega)
    have pos := preserve im.position alloc (by omega)
    have mid := OwnerDual.start root.image pos.image (by omega)
    rw [bind commit]
    rcases second mid (by omega) (by omega) with ⟨good,w,done,moved,ml,pl⟩|⟨bad,w,err,tr⟩
    · have bu := preserve (At.mk alloc.left bl) moved (by omega)
      have ca := preserve (At.mk alloc.right cl) moved (by omega)
      refine .inl ⟨⟨ok,good⟩,w,done,
        ⟨⟨⟨moved.left,ml.trans m⟩,ca,⟨moved.right,pl.trans p⟩,bu⟩,?_,moved.quiet.trans alloc.quiet⟩⟩
      rintro j ⟨r,k,i,g⟩
      rw [moved.frame _ (by rw [ml,m];exact r) (by rw [pl,p];exact i),
        alloc.frame _ (by rw [bl];exact g) (by rw [cl];exact k)]
    · exact .inr ⟨mt And.right bad,w,err,tr.trans alloc.quiet⟩
  · exact .inr ⟨mt And.left no,v,LaneEndCounter.fail err _,h⟩

end Program.BackstopReleaseFrame
