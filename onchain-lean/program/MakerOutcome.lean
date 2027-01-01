import MakerSigned

namespace Program.MakerOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)
open MakerEntered MakerSigned

def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, MakerPublish.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (MakerPublish.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) :=
  (Accept s p xs len e keys ∧ ∃ post, MakerPublish.entry p s = .ok () post ∧ Effect s post p xs len e)
  ∨ (¬Accept s p xs len e keys ∧ Denied s p)

theorem denied (err : MakerPublish.entry p s = .err code post) (quiet : traceOf post = traceOf s) :
    Denied s p := ⟨code,post,err,quiet,by rw [err];rfl⟩

include h

theorem dynamic (many : 3 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) :
    MakerPublish.entry p s = update p xs t :=
  (dispatch h.input.wire h.input.low many tag).trans (MakerClock.bind ok _)

theorem rejected (many : 3 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) (bad : fault s p xs len e = some code) :
    MakerPublish.entry p s = .err code (MakerClock.stamp t) ∧
      Frame s (MakerClock.stamp t) 232 := by
  obtain ⟨_,_,_,fr,inputs⟩ := entered h ok
  obtain ⟨err,frame⟩ := MakerUpdate.refused inputs bad
  exact ⟨(dynamic h many tag ok).trans err,compose fr frame⟩

theorem publish (many : 3 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) : Receipt s p xs len e keys := by
  obtain ⟨three,orig,ready,fr,inputs⟩ := entered h ok
  have guard : fault s p xs len e = none ↔ Update s p xs len e := MakerUpdate.decision inputs
  cases eq : fault s p xs len e with
  | none =>
    obtain ⟨post,done,result⟩ := MakerUpdate.committed inputs eq
    exact .inl ⟨(decision h).mpr ⟨three,orig,tag,ready,guard.mp eq⟩,post,
      (dynamic h many tag ok).trans done,MakerUpdate.lift fr result⟩
  | some c =>
    obtain ⟨err,frame⟩ := rejected h many tag ok eq
    refine .inr ⟨?_,denied err frame.trace⟩
    intro yes
    have no := guard.mpr ((decision h).mp yes).2.2.2.2
    cases (eq.symm.trans no)

theorem outcome : Receipt s p xs len e keys := by
  by_cases many : 3 ≤ xs.length
  · by_cases tag : Select s p len xs
    · cases eq : gate p len xs s with
      | ok _ t => exact publish h many tag eq
      | err c t =>
        have quiet := MakerGuard.quiet (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
          (OwnerPair.program p xs len) len (UInt64.ofNat xs.length) s
        change observed (gate p len xs s) = _ at quiet
        rw [eq] at quiet
        have err : MakerPublish.entry p s = .err c t := by
          rw [dispatch h.input.wire h.input.low many tag]
          simp only [Bind.bind,SolanaM.bind,eq]
        refine .inr ⟨?_,denied err quiet⟩
        intro yes
        obtain ⟨three,orig,_,ready,_⟩ := (decision h).mp yes
        obtain ⟨_,hit⟩ := (spec h three orig).iff.mpr ready
        cases (eq.symm.trans hit)
    obtain ⟨_,err⟩ := wrong h.input.wire h.input.low many tag
    exact .inr ⟨fun yes => tag ((decision h).mp yes).2.2.1,denied err rfl⟩
  · refine .inr ⟨?_,denied (small h.input.wire (by omega)) rfl⟩
    intro yes
    have := ((decision h).mp yes).1
    omega

end Program.MakerOutcome
