import MakerManageReadback

namespace Program.MakerManageOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open MakerManageBank
variable (h : Context s p xs len e keys)
open MakerManageAccess (entered)
open MakerClock (stamp)
open MakerManageInput
open MakerManageReadback (Output)

variable {code : Ptr}
def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, MakerManage.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (MakerManage.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) :=
  (Accept s p xs len e keys ∧ ∃ post, MakerManage.entry p s = .ok () post ∧ Output s post p xs len e)
  ∨ (¬Accept s p xs len e keys ∧ Denied s p)

theorem denied (err : MakerManage.entry p s = .err code post) (quiet : traceOf post = traceOf s) :
    Denied s p := ⟨code,post,err,quiet,by rw [err];rfl⟩

include h

theorem manage (many : 3 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) : Receipt s p xs len e keys := by
  obtain ⟨three,orig,auth,fr⟩ := entered h ok
  have run : MakerManage.entry p s = update p xs t :=
    (dispatch h.input.wire h.input.low many tag).trans (MakerClock.bind ok _)
  rw [MakerManageInput.check h ok] at run
  cases eq : MakerManageCheck.fault e (row s p xs 2) (arg s p xs len) with
  | none =>
    have live := MakerManageCheck.pass.mp eq
    have yes := (MakerManageInput.decision h).mpr ⟨three,orig,tag,auth,live⟩
    obtain ⟨post,commit,out⟩ := MakerManageWrite.committed (input h ok) live
    rw [eq] at run
    exact .inl ⟨yes,post,run.trans commit,MakerManageReadback.committed h yes ok out⟩
  | some pair =>
    obtain ⟨c,used⟩ := pair
    rw [eq] at run
    have reject : ¬ Accept s p xs len e keys := by
      intro yes
      cases eq.symm.trans (MakerManageCheck.pass.mpr yes.2.2.2.2)
    cases used
    · exact .inr ⟨reject,denied run fr.trace⟩
    · exact .inr ⟨reject,denied run (clock h ok).trace⟩

theorem outcome : Receipt s p xs len e keys := by
  by_cases many : 3 ≤ xs.length
  · by_cases tag : Select s p len xs
    · cases eq : gate p len xs s with
      | ok _ t => exact manage h many tag eq
      | err c t =>
        have quiet := MakerManageBank.quiet (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
          (OwnerPair.program p xs len) len (UInt64.ofNat xs.length) s
        change observed (gate p len xs s) = _ at quiet
        rw [eq] at quiet
        have err : MakerManage.entry p s = .err c t := by
          rw [dispatch h.input.wire h.input.low many tag]
          simp only [Bind.bind,SolanaM.bind,eq]
        refine .inr ⟨?_,denied err quiet⟩
        intro yes
        obtain ⟨three,orig,_,ready,_⟩ := (MakerManageInput.decision h).mp yes
        obtain ⟨_,hit⟩ := (MakerManageAccess.spec h three orig).iff.mpr ready
        cases (eq.symm.trans hit)
    obtain ⟨_,err⟩ := wrong h.input.wire h.input.low many tag
    exact .inr ⟨fun yes => tag ((MakerManageInput.decision h).mp yes).2.2.1,denied err rfl⟩
  · refine .inr ⟨?_,denied (small h.input.wire (by omega)) rfl⟩
    intro yes
    have := ((MakerManageInput.decision h).mp yes).1
    omega

end Program.MakerManageOutcome
