import BackstopReleaseReadback
import BackstopReleaseQuiet
import BackstopReleaseReceipt

namespace Program.BackstopReleaseSigned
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
open BackstopReleaseRoute (slots remaining prepare call)
open BackstopReleasePrepare (checked passed)
open BackstopReleasePrefix (Typed Prefix)
open BackstopReleaseWritten (Resolution Written failed)
open BackstopReleaseReadback (Writes readback preserve)
open BankTable (records)
open BankWire (message)
open CollectSequence (bind)
open GovernProof (Success)
variable {logs : List Bytes}

/-- Only an already admitted pair needs the initialized account widths
used by the shared carry and principal theorems. In particular, neither
membership nor budget nor capacity is assumed to have an exact length. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  base : BackstopReleasePrepare.Bank s p len xs rt rows
  space : 1504 < s.stackSp.toNat
  initialized : ∀ f tail, rows = Fixed.list f tail →
    approved rt (message s p xs len) f tail → Typed f
  residual : ∀ f tail, rows = Fixed.list f tail → approved rt (message s p xs len) f tail →
    ∀ t, prepare (slots p len xs) (remaining xs) s = .ok () t →
      read f.position.raw.data 149 8 ≠ 0 → read f.margin.raw.data 80 2 = 0 →
        BackstopReleaseDynamic.Service s t p len xs rt f


open LaneEndWire (writePos)

/-- Removing this contribution changes neither signed exposure nor the
market claims journal, at any common price and funding snapshot. The
owner's funded carry is a separate allocation in the cash ledger. -/
def contribution (a : Raw) (price index : Int) :=
  let q := RiskWire.signed a.data 57 8
  RiskWire.signed a.data 97 16 + RiskWire.signed a.data 113 16 +
    q * price - RiskWire.signed a.data 65 16 - q * index + RiskWire.signed a.data 81 16

structure Journal (f : Fixed) (y : State) : Prop where
  lots : RiskWire.signed f.position.raw.data 57 8 = 0
  value : ∀ price index, contribution f.position.raw price index = 0
  market : read (writePos f.position.raw y).data 53 4 = read f.position.raw.data 53 4
  trading : RiskWire.signed (writePos f.position.raw y).data 97 16 = 0
  funding : RiskWire.signed (writePos f.position.raw y).data 113 16 = 0
  baseHold : read f.capacity.raw.data 86 8 = 0
  cashHold : read f.position.raw.data 137 8 = 0
  closed : byte (writePos f.position.raw y) 44 = 1
  drained : read (writePos f.position.raw y).data 45 8 = 0 ∧
    read (writePos f.position.raw y).data 149 8 = 0

theorem journal (typed : Typed f) (ok : approved rt msg f rest)
    (settled : settle (state f z) false = some y) : Journal f y := by
  obtain ⟨_,_,_,_,_,_,_,q,basis,check,trading,funding,base,cash,_⟩ := ok
  obtain ⟨trade,fund,market,_⟩ := LaneEndField.claims typed.position y
  have effect := BackstopReleaseReceipt.effect settled
  obtain ⟨_,drain,fraction,closed⟩ := LaneEndField.cleared typed.position
    effect.drained.1 effect.drained.2
  refine ⟨?_,?_,market,?_,?_,base,cash,?_,drain,fraction⟩
  · simp [RiskWire.signed,q]
  · intro price index
    simp [contribution,RiskWire.signed,q,basis,check,trading,funding]
  · rw [trade];simp [RiskWire.signed,trading]
  · rw [fund];simp [RiskWire.signed,funding]
  · rw [closed,effect.retired.2.1];rfl

def Committed (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) :=
  ∃ f tail z y, rows = Fixed.list f tail ∧
    attempt rt s.slot (message s p xs len) rows =
      (some (BackstopReleaseRule.outputs f tail z y),events s.slot f (state f z) y) ∧
    records t p xs = (BackstopReleaseRule.outputs f tail z y).map (·.raw) ∧
    MakerReadback.Balances s t p xs ∧ BankRetain.Preserved s t p xs len (Writes s p xs z) ∧
    Written s t p len xs f z y ∧ approved rt (message s p xs len) f tail ∧
    choice rt f tail = some z ∧ settle (state f z) false = some y ∧
    BackstopReleaseReceipt.Effect f z y ∧ Journal f y

def Receipt (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rt : Runtime)
    (rows : List Row) : SvmStep Unit → Prop
  | .ok _ t => Committed s t p len xs rt rows
  | .err e t => ∃ logs, attempt rt s.slot (message s p xs len) rows = (none,logs) ∧
      traceOf t = traceOf (OwnerTriple.logged s logs) ∧ OwnerReceipt.visible s (.err e t) = s

theorem reduce :
    attempt rt slot msg (f.list rest) =
    if approved rt msg f rest then
      match choice rt f rest with
      | none => (none,[])
      | some z =>
        match settle (state f z) false with
        | none => (none,failed f z)
        | some y => (some (BackstopReleaseRule.outputs f rest z y),events slot f (state f z) y)
    else (none,[]) := by
  have noValue {α : Type} {m : Option α} (no : ∀ y, ¬m = some y) : m = none := by
    cases m with
    | none => rfl
    | some a => exact (no a rfl).elim
  cases f
  unfold attempt Fixed.list
  simp only [Id.run,pure]
  split
  · split
    · rename_i z eq
      rw [eq]
      split
      · rename_i v ok
        simp [ok]
      · rename_i no
        simp at no
        simp only [noValue no,failed]
    · rename_i no
      simp at no
      rw [noValue no]
  · rfl

theorem response (h : Prefix s p len xs rt f rest)
    (ok : approved rt (message s p xs len) f rest)
    (ans : Resolution s p len xs f (choice rt f rest) (BackstopRelease.entry p s)) :
    Receipt s p len xs rt (f.list rest) (BackstopRelease.entry p s) := by
  rcases ans with ⟨z,y,t,chosen,yes,op,out⟩|⟨e,t,err,bad⟩
  · rw [op,Receipt]
    have frame := preserve h out
    exact ⟨f,rest,z,y,rfl,BackstopReleaseReceipt.accepted.mpr ⟨ok,z,y,chosen,yes,rfl,rfl⟩,
      readback h out,frame.2,frame.1,out,ok,chosen,yes,BackstopReleaseReceipt.effect yes,
      journal h.typed ok yes⟩
  · rw [err,Receipt]
    rcases bad with ⟨no,quiet⟩|⟨z,chosen,no,tr⟩
    · exact ⟨[],by rw [reduce,ite_eq_left ok,no],by rw [OwnerTriple.noneLogged];exact quiet,rfl⟩
    · exact ⟨failed f z,by rw [reduce,ite_eq_left ok,chosen];simp only [no],tr,rfl⟩

theorem release (b : Bank s p len xs rt (f.list rest)) :
    Receipt s p len xs rt (f.list rest) (BackstopRelease.entry p s) := by
  have base := b.base
  have bank := base.input.bank
  have dispatch := BackstopReleaseRoute.dispatch bank.wire bank.low (BackstopReleaseHeader.many base.input)
  by_cases yes : approved rt (message s p xs len) f rest
  · obtain ⟨t,op,fr⟩ := passed base yes.1 yes
    have h := BackstopReleasePrefix.build base.input yes (b.initialized f rest rfl yes) b.space base.aligned
    apply response h yes
    rw [dispatch,ite_eq_left yes.1,call,bind op]
    exact BackstopReleaseDynamic.run h fr (b.residual f rest rfl yes t op)
  · have no : attempt rt s.slot (message s p xs len) (f.list rest) = (none,[]) := by
      rw [reduce,ite_eq_right yes]
    rw [dispatch]
    split
    · rename_i sel
      cases op : prepare (slots p len xs) (remaining xs) s with
      | ok r t =>
        cases r
        exact (yes (checked base sel op).1).elim
      | err e t =>
        have quiet := BackstopReleaseQuiet.silent (slots p len xs) (remaining xs) s
        rw [op] at quiet
        rw [call,LaneEndCounter.fail op,Receipt]
        exact ⟨[],no,by rw [OwnerTriple.noneLogged];exact quiet,rfl⟩
    · exact ⟨[],no,by rw [OwnerTriple.noneLogged],rfl⟩

variable (b : Bank s p len xs rt rows)
include b

theorem entry :
    Receipt s p len xs rt rows (BackstopRelease.entry p s) := by
  have sz := b.base.input.count
  by_cases few : xs.length < 6
  · rw [BackstopReleaseRoute.small b.base.input.bank.wire few,Receipt]
    refine ⟨[],?_,by rw [OwnerTriple.noneLogged],rfl⟩
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] => rfl
    | _::_::_::_::_::_::_ => simp only [List.length_cons] at sz;omega
  · match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] =>
      simp only [List.length_nil,List.length_cons] at sz;omega
    | o::m::c::a::r::d::tail => exact release (f:=⟨o,m,c,a,r,d⟩) (rest:=tail) b

theorem complete :
    Success (BackstopRelease.entry p s) ↔
      ∃ out logs, attempt rt s.slot (message s p xs len) rows = (some out,logs) := by
  have h := entry b
  cases op : BackstopRelease.entry p s with
  | ok r t =>
    cases r
    rw [op,Receipt] at h
    obtain ⟨_,_,_,_,_,yes,_⟩ := h
    exact ⟨fun _ => ⟨_,_,yes⟩,fun _ => ⟨t,rfl⟩⟩
  | err e t =>
    rw [op,Receipt] at h
    obtain ⟨logs,no,_⟩ := h
    simp [Success,no]

theorem accepted : BackstopRelease.entry p s = .ok () t →
    Committed s t p len xs rt rows := by
  intro op
  have receipt := entry b
  rw [op,Receipt] at receipt
  exact receipt

theorem refused :
    (attempt rt s.slot (message s p xs len) rows).1 = none ↔
      ∃ code post, BackstopRelease.entry p s = .err code post ∧
        traceOf post = traceOf (OwnerTriple.logged s (attempt rt s.slot (message s p xs len) rows).2) ∧
        OwnerReceipt.visible s (BackstopRelease.entry p s) = s := by
  have h := entry b
  cases op : BackstopRelease.entry p s with
  | ok r t =>
    cases r
    rw [op,Receipt] at h
    obtain ⟨_,_,_,_,_,yes,_⟩ := h
    simp [yes]
  | err e t =>
    rw [op,Receipt] at h
    obtain ⟨ev,no,trace,rollback⟩ := h
    rw [no]
    exact ⟨fun _ => ⟨e,t,rfl,trace,rollback⟩,fun _ => rfl⟩

end Program.BackstopReleaseSigned
