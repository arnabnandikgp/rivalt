import BackstopReleaseFinish

namespace Program.BackstopReleaseTail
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
open BackstopReleaseFrame (Layout Data Outside Effect Revised close preserve update)
open BackstopReleaseTransition (transition After Changed)
open LaneEndMovementFields (record)
open FundBuffer (Source)
open LaneEndBudgetFields (marginPrefix)
open LaneEndRule (decision checked changed)
open BackstopReleaseEvents (Ready)
open BackstopReleaseFinish (finalEvents emit)
open OwnerScratch (keepInput)

structure Setup (s : SvmState) (q : Slots) (f : Fixed) : Prop where
  room : 480 < s.stackSp.toNat
  under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  low : s.stackSp.toNat ≤ (keyPtr q.m).toNat
  margin : BytesAt s (keyPtr q.m) (asBytes f.margin.raw.account.key)
  capacity : BytesAt s (keyPtr q.c) (asBytes f.capacity.raw.account.key)
  position : BytesAt s (keyPtr q.p) (asBytes f.position.raw.account.key)

theorem keyAfter {p : Ptr} {k : Key} (out : Changed s t q f y)
    (im : BytesAt s p (asBytes k)) (low : t.stackSp.toNat ≤ p.toNat)
    (apart : (p.toNat+32 ≤ (dataPtr q.m).toNat ∨ (dataPtr q.m).toNat+1698 ≤ p.toNat) ∧
      (p.toNat+32 ≤ (dataPtr q.c).toNat ∨ (dataPtr q.c).toNat+f.capacity.raw.data.length ≤ p.toNat) ∧
      p.toNat+32 ≤ (dataPtr q.p).toNat ∧ p.toNat+32 ≤ (dataPtr q.b).toNat) :
    Source t p (asBytes k) := by
  refine ⟨⟨im.fits,?_⟩,low⟩
  intro i hi
  have bound := im.fits
  rw [asBytes,width] at hi bound
  have off : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [out.unchanged _ (by unfold Outside inSpanNat;omega),im.data]

structure Commit (s u : SvmState) (q : Slots) (f : Fixed) (x y : State) : Prop extends
    Data u q f (writeMargin f.margin.raw y) (writeCap f.capacity.raw y)
      (writePos f.position.raw y) (writeBudget f.budget.raw y) where
  outside : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside q f j → u.mem j = s.mem j
  trace : traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot f x y))

theorem parts :
    BackstopRelease.finish q.m q.c q.p q.b s =
      (transition q >>= fun _ => emit q (s.readU64 (dataPtr q.p+45))) s := by
  rw [transition,GovernRole.assoc]
  unfold BackstopRelease.finish emit LaneEndPrincipal.move close
  by_cases h : s.readU64 (dataPtr q.p + 45) > 0 <;>
    simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,h,ite_true,ite_false] <;>
    cases (Owner.move (dataPtr q.p+45) (dataPtr q.m+83) (s.readU64 (dataPtr q.p+45)) s) <;> rfl

variable (loc : Layout q f) (h : Setup s q f)
include loc h

theorem ready (run : transition q s = .ok () t) (out : Changed s t q f y) :
    Ready t q f y := by
  have eq := BackstopReleaseTransition.silent _ _ _ run
  have low : t.stackSp.toNat ≤ (keyPtr q.m).toNat := eq ▸ h.low
  have a := loc.root
  have b := loc.before
  have c := loc.cap
  have d := loc.middle
  have e := loc.pos
  have g := loc.after
  have distinct : q.m ≠ q.p := by
    intro same
    rw [same] at b
    omega
  exact ⟨eq ▸ h.room,eq ▸ h.under,eq ▸ h.aligned,distinct,loc.ms,loc.ps,out.margin.size,
    out.capacity.size.symm ▸ loc.cs,keyAfter out h.margin low (by omega),
    keyAfter out h.capacity (by omega) (by omega),keyAfter out h.position (by omega) (by omega),
    ⟨out.margin.image,by omega⟩,⟨out.capacity.image,by omega⟩,⟨out.position.image,by omega⟩⟩

theorem receipt (start : After s q f z)
    (fund : Funded f.margin.raw f.position.raw (state f z).money paid) :
    (settle (state f z) false = some (result (state f z) false paid) ∧
      ∃ u, BackstopRelease.finish q.m q.c q.p q.b s = .ok () u ∧
        Commit s u q f (state f z) (result (state f z) false paid)) ∨
    (settle (state f z) false = none ∧ ∃ e t,
      BackstopRelease.finish q.m q.c q.p q.b s = .err e t ∧ traceOf t = traceOf s) := by
  rcases BackstopReleaseTransition.receipt loc start fund with ⟨done,t,run,out⟩|⟨no,e,t,err,tr⟩
  · have input := ready loc h run out
    have amount : (s.readU64 (dataPtr q.p+45)).toNat = read f.position.raw.data 45 8 := by
      have size := start.position.size
      exact (read64 start.position.image 45 (by omega)).trans
        ((LaneEndFunding.amount fund).1.trans fund.principal.symm)
    obtain ⟨u,op,tr,frame⟩ := BackstopReleaseFinish.finish done input amount
    have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) out.quiet
    rw [stamp,LaneEndTail.logs out.quiet] at tr
    have eq := congrArg UInt64.toNat (BackstopReleaseTransition.silent _ _ _ run)
    have hi := h.low
    have a := loc.root
    have b := loc.before
    have c := loc.cap
    have d := loc.middle
    have e := loc.pos
    have g := loc.after
    refine .inl ⟨done,u,?_,⟨⟨⟨keepInput out.margin.image (by omega) frame,out.margin.size⟩,
      ⟨keepInput out.capacity.image (by omega) frame,out.capacity.size⟩,
      ⟨keepInput out.position.image (by omega) frame,out.position.size⟩,
      ⟨keepInput out.budget.image (by omega) frame,out.budget.size⟩⟩,?_,tr⟩⟩
    · rw [parts,bind run];exact op
    · intro j above away
      exact (frame.keep j (by omega)).trans (out.unchanged j away)
  · exact .inr ⟨no,e,t,by rw [parts];exact LaneEndCounter.fail err _,tr⟩

end Program.BackstopReleaseTail
