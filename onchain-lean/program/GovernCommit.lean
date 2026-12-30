import GovernEmit

namespace Program.GovernCommit
variable {full : LeanSVM.Ptr}
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)
open GovernRisk
open GovernWords
open GovernWrites
open GovernReport

/-! The pre-event state contains all updates. The log call writes
only below the stack pointer, so the receipt retains each byte. -/

structure Effects (s post : SvmState) (mp sp ap : Ptr) (x y z event : Bytes) : Prop where
  market : BytesAt post mp x
  state : BytesAt post sp y
  risk : BytesAt post ap z
  frame : ∀ a : Ptr, s.stackSp.toNat ≤ a.toNat → ¬inSpanNat mp x.length a →
    ¬inSpanNat sp y.length a → ¬inSpanNat ap z.length a → post.mem a = s.mem a
  trace : traceOf post = traceOf (OwnerTriple.logged s [event])

theorem issued {s t u post : SvmState} {mp sp ap : Ptr} {x y z event : Bytes}
    (f : Frame s t 360) (w : Three t u mp sp ap x y z) (level : u.stackSp = t.stackSp)
    (above : t.stackSp.toNat ≤ mp.toNat) (em : GovernEmit.Emits u post event) :
    Effects s post mp sp ap x y z event := by
  have frame : Below u post post.stackSp := ⟨rfl,em.keep⟩
  have first := w.first
  have last := w.last
  have lev := f.level
  refine ⟨keepInput w.market (by rw [level];omega) frame,keepInput w.state (by rw [level];omega) frame,
    keepInput w.risk (by rw [level];omega) frame,?_,
    em.trace.trans (OwnerEmit.loggedTrace _ (w.quiet.trans f.trace))⟩
  intro a h i j k
  exact (em.keep a (by rw [level];omega)).trans ((w.frame a i j k).trans (f.keep a h))

theorem commit {s t : SvmState} {mp sp ap ip : Ptr} {m st a : Raw} {ix : Bytes}
    {slot : Nat} (f : Frame s t 360) (time : s.slot.toNat = slot)
    (im : Views t mp sp ap ip m st a ix) (n q : UInt64) :
    let rev := OwnerMove.amount ix
    let v := t.readU16 (ip+16)
    let bps := read ix 16 2
    ∃ post, Govern.event mp sp ap rev (t.readU16 (mp+81)) (posted t mp sp ap v n q) = .ok () post ∧
      Effects s post mp sp ap (marketBytes m bps) (stateBytes st n) (riskBytes a bps n q)
        (notify slot m rev n q bps) := by
  have tick : t.slot = s.slot := congrArg (fun x => x.2.1) f.trace
  let v := t.readU16 (ip+16)
  obtain ⟨post,ok,em⟩ := GovernEmit.emitted (inputs im v n q) (OwnerMove.amount ix)
  have same : (posted t mp sp ap v n q).slot.toNat = slot := (congrArg UInt64.toNat tick).trans time
  rw [same] at em
  have h := issued f (writes im v n q) rfl im.above em
  have req : v.toNat = read ix 16 2 := (image im).requested
  rw [req] at h
  exact ⟨post,ok,h⟩

def output (e : Env) (ix : Bytes) (g p d m st a : Raw) (n q : UInt64) : GovernContract.Result :=
  let bps := read ix 16 2
  ([g,p,d,{m with data := marketBytes m bps},{st with data := stateBytes st n},
    {a with data := riskBytes a bps n q}],[notify e.clock.slot m (OwnerMove.amount ix) n q bps])

theorem request {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) (z : GovernContract.Result) :
    GovernContract.Contract e ix [g,p,d,m,st,a] z ↔ Authorized e g p d m st a ∧ Allowed m st a ix ∧
      ∃ n q, Transfer.next (OwnerMove.amount ix) = some n ∧ Transfer.next (word a 230) = some q ∧
      z = output e ix g p d m st a n q := by
  have len : ix.length = 18 := link.length
  simp only [GovernContract.Contract,GovernContract.Maintenance,link.tag,len,Authorized,Snapshot,seeds,
    Allowed,output,marketBytes,stateBytes,riskBytes,OwnerMove.amount,true_and,and_assoc,Transfer.next_iff]

def Agrees (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (g p d m st a : Raw) (ix : Bytes) (step : SvmStep Unit) : Prop :=
  match step with
  | .err code t =>
      (¬ ∃ z, GovernContract.Contract e ix [g,p,d,m,st,a] z) ∧ OwnerReceipt.visible s step = s ∧
      (Authorized e g p d m st a → traceOf t = traceOf s ∧
        ((Allowed m st a ix → code = 6010) ∧ (¬ Allowed m st a ix → code = 6007)))
  | .ok _ post => ∃ x y z event, GovernContract.Contract e ix [g,p,d,m,st,a] ([g,p,d,x,y,z],[event]) ∧
      Effects s post (data i xs 3) (data i xs 4) (data i xs 5) x.data y.data z.data event

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) :
    Agrees s i xs e g p d m st a ix (Govern.entry i s) := by
  rw [route link]
  cases ok : admit i xs full s with
  | err code t =>
    have no : Authorized e g p d m st a → byte st 50 ≠ 2 := by
      intro auth active
      obtain ⟨_,h⟩ := (decision link).iff.mpr ⟨auth,active⟩
      rw [ok] at h
      contradiction
    refine ⟨?_,rfl,?_⟩
    · rintro ⟨z,h⟩
      obtain ⟨auth,allowed,_⟩ := (request link z).mp h
      exact no auth allowed.1
    intro auth
    obtain ⟨u,pair⟩ := (GovernGate.ready link.shared).mpr ⟨auth.1,auth.2.1⟩
    have keep := (GovernGate.images link.shared pair).frame.trace
    have denied := inactive link pair (no auth)
    rw [ok] at denied
    cases denied
    exact ⟨keep,fun allowed => False.elim (no auth allowed.1),fun _ => rfl⟩
  | ok v t =>
    cases v
    have auth := ((decision link).iff.mp ⟨_,ok⟩).1
    have f := (decision link).frame _ ok
    have im := views link f
    have words := image im
    dsimp only
    rw [GovernRevision.revisionStep _ _ _ _ _ (layout im)]
    by_cases allowed : Allowed m st a ix
    case neg =>
      rw [ite_eq_right (mt (GovernWords.guard im).mp allowed)]
      exact ⟨fun ⟨z,h⟩ => allowed ((request link z).mp h).2.1,rfl,
        fun _ => ⟨f.trace,fun h => False.elim (allowed h),fun _ => rfl⟩⟩
    have rev : word st 42 = OwnerMove.amount ix := allowed.2.1
    have wanted : t.readU64 (message i xs+8) = OwnerMove.amount ix := words.expected
    rw [ite_eq_left ((GovernWords.guard im).mpr allowed),words.revision,rev,words.counter,wanted]
    cases first : Transfer.next (OwnerMove.amount ix) with
    | none =>
      refine ⟨?_,rfl,fun _ => ⟨f.trace,fun _ => rfl,fun no => False.elim (no allowed)⟩⟩
      rintro ⟨z,h⟩
      obtain ⟨_,_,_,_,next,_⟩ := (request link z).mp h
      rw [first] at next
      contradiction
    | some n =>
      cases second : Transfer.next (word a 230) with
      | none =>
        refine ⟨?_,rfl,fun _ => ⟨f.trace,fun _ => rfl,fun no => False.elim (no allowed)⟩⟩
        rintro ⟨z,h⟩
        obtain ⟨_,_,_,_,_,next,_⟩ := (request link z).mp h
        rw [second] at next
        contradiction
      | some q =>
        have eq : OwnerMove.amount ix + 1 = n := by
          unfold Transfer.next at first
          split at first
          · exact Option.some.inj first
          · contradiction
        obtain ⟨post,run,effects⟩ := commit f link.slot im n q
        dsimp only
        rw [eq]
        unfold posted at run
        rw [run]
        have contract := (request link _).mpr ⟨auth,allowed,n,q,first,second,rfl⟩
        exact ⟨_,_,_,_,contract,effects⟩

theorem accepted {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) :
    GovernProof.Success (Govern.entry i s) ↔ ∃ z, GovernContract.Contract e ix [g,p,d,m,st,a] z := by
  have result := receipt link
  cases step : Govern.entry i s with
  | err code u =>
    rw [step] at result
    exact ⟨fun ⟨_,ok⟩ => by contradiction,fun h => False.elim (result.1 h)⟩
  | ok v post =>
    rw [step] at result
    obtain ⟨_,_,_,_,h,_⟩ := result
    exact ⟨fun _ => ⟨_,h⟩,fun _ => ⟨post,by cases v;rfl⟩⟩

end Program.GovernCommit
