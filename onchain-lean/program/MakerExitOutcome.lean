import MakerExitReadback

namespace Program.MakerExitOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitRoute MakerExitBound MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds authorized)
open BankWire
open BankTable (descriptor)
open MakerWire (row)
open MakerExitBank MakerExitAccess
variable (h : Context s p xs len e keys)
variable {post : SvmState} {rr mm : Raw} {code : Ptr}
open MakerExitSigned
open MakerSigned (rows)
open MakerExitReadback (Output committed)

def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, MakerExit.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (MakerExit.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerExitRequest.Env) (keys : Nat → Key) :=
  (Accept s p xs len e keys ∧ ∃ post, MakerExit.entry p s = .ok () post ∧ Output s post p xs len e)
  ∨ (¬Accept s p xs len e keys ∧ Denied s p)

theorem denied (err : MakerExit.entry p s = .err code post) (quiet : traceOf post = traceOf s) :
    Denied s p := ⟨code,post,err,quiet,by rw [err];rfl⟩

include h

theorem retire (many : 3 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) : Receipt s p xs len e keys := by
  obtain ⟨three,orig,auth,fr⟩ := entered h ok
  have run : MakerExit.entry p s = update p xs t :=
    (dispatch h.input.wire h.input.low many tag).trans (MakerClock.bind ok _)
  have proof := inner h tag ok
  cases eq : update p xs t with
  | ok _ post =>
    rw [eq,MakerExitRequest.Output] at proof
    obtain ⟨rr,mm,exec,fields,saved⟩ := proof
    exact .inl ⟨(decision h).mpr ⟨three,orig,tag,auth,output exec⟩,
      post,run.trans eq,committed h ok exec fields saved⟩
  | err c post =>
    rw [eq,MakerExitRequest.Output] at proof
    obtain ⟨fail,_,rfl⟩ := proof
    refine .inr ⟨?_,denied (run.trans eq) fr.trace⟩
    intro yes
    have good := ready.mp ((decision h).mp yes).2.2.2.2
    rcases MakerExitRequest.refusal.mp fail with no|no|no
    · exact no tag.2
    · exact Bool.noConfusion (auth.symm.trans no)
    · exact good (MakerExitRule.refusal.mpr no)

theorem outcome : Receipt s p xs len e keys := by
  by_cases many : 3 ≤ xs.length
  · by_cases tag : Select s p len xs
    · cases eq : gate p len xs s with
      | ok _ t => exact retire h many tag eq
      | err c t =>
        have quiet := MakerExitGuard.quiet (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
          (OwnerPair.program p xs len) (UInt64.ofNat xs.length) s
        change observed (gate p len xs s) = _ at quiet
        rw [eq] at quiet
        have err : MakerExit.entry p s = .err c t := by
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

end Program.MakerExitOutcome
