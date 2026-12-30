import FirmReplaceReadback

namespace Program.FirmReplaceOutcome
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)
open FirmReplaceBank
variable (h : Context s p xs len e keys)
open FirmReplaceAccess FirmReplaceInput
open FirmReplaceReadback
variable {code : Ptr}

def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, FirmPublish.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (FirmPublish.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) (keys : Nat → Key) :=
  (Accept s p xs len e keys ∧ ∃ post, FirmPublish.entry p s = .ok () post ∧ Output s post p xs len e)
  ∨ (¬Accept s p xs len e keys ∧ Denied s p)

theorem denied (err : FirmPublish.entry p s = .err code post) (quiet : traceOf post = traceOf s) :
    Denied s p := ⟨code,post,err,quiet,by rw [err];rfl⟩

include h

theorem replace (many : 4 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) : Receipt s p xs len e keys := by
  obtain ⟨four,orig,auth,fr⟩ := entered h ok
  have run : FirmPublish.entry p s = update p len xs t :=
    (dispatch h.input.wire h.input.low many tag).trans (MakerClock.bind ok _)
  obtain ⟨proof,frame⟩ := inner h ok
  cases eq : update p len xs t with
  | ok _ post =>
    rw [eq,FirmInstalledWriter.Outcome] at proof
    obtain ⟨out,done,effect,write,_⟩ := proof
    have yes : result s p xs len e ≠ none := by rw [show result s p xs len e = some out from done];simp
    exact .inl ⟨(decision h).mpr ⟨four,orig,tag,auth,yes⟩,
      post,run.trans eq,committed h tag ok frame done effect write⟩
  | err c post =>
    rw [eq,FirmInstalledWriter.Outcome] at proof
    obtain ⟨fail,quiet,_⟩ := proof
    exact .inr ⟨fun yes => yes.2.2.2.2 fail,denied (run.trans eq) (quiet.trans fr.trace)⟩

theorem outcome : Receipt s p xs len e keys := by
  by_cases many : 4 ≤ xs.length
  · by_cases tag : Select s p len xs
    · cases eq : gate p len xs s with
      | ok _ t => exact replace h many tag eq
      | err c t =>
        have quiet := FirmReplaceGuard.quiet (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
          (accPtr p xs 3) (OwnerPair.program p xs len) len (UInt64.ofNat xs.length) s
        change observed (gate p len xs s) = _ at quiet
        rw [eq] at quiet
        have err : FirmPublish.entry p s = .err c t := by
          rw [dispatch h.input.wire h.input.low many tag]
          simp only [Bind.bind,SolanaM.bind,eq]
        refine .inr ⟨?_,denied err quiet⟩
        intro yes
        obtain ⟨four,orig,_,ready,_⟩ := (decision h).mp yes
        obtain ⟨_,hit⟩ := (spec h four orig).iff.mpr ready
        cases (eq.symm.trans hit)
    obtain ⟨_,err⟩ := wrong h.input.wire h.input.low many tag
    exact .inr ⟨fun yes => tag ((decision h).mp yes).2.2.1,denied err rfl⟩
  · refine .inr ⟨?_,denied (small h.input.wire (by omega)) rfl⟩
    intro yes
    have := ((decision h).mp yes).1
    omega

end Program.FirmReplaceOutcome
