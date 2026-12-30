import FirmReadback

namespace Program.FirmOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmBank
variable (h : Context s p xs len e keys)
open FirmEntered
open FirmReadback (Output committed)

def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, FirmChange.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (FirmChange.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (move : Bool) :=
  (Accept s p xs len e keys move ∧
    ∃ post, FirmChange.entry p s = .ok () post ∧ Output s post p xs len e move)
  ∨ (¬Accept s p xs len e keys move ∧ Denied s p)

theorem denied {c : Ptr} (err : FirmChange.entry p s = .err c post) (quiet : traceOf post = traceOf s) :
    Denied s p := ⟨c,post,err,quiet,by rw [err];rfl⟩

variable (tag : Select s p len xs move)
include h tag

theorem changeBinding (ok : gate p len xs move s = .ok () t) : Receipt s p xs len e keys move := by
  obtain ⟨two,orig,auth,_⟩ := entered h ok
  obtain ⟨run,fr⟩ := FirmEntered.run h tag ok
  rw [FirmRun.result] at run
  by_cases live : current e (row s p xs 0) (row s p xs 1) (arg s p xs len) move = true
  · rw [ite_eq_left live] at run
    by_cases fit : room (row s p xs 1) move = true
    · rw [ite_eq_left fit] at run
      have im := BankTable.slot (i := 1) (table h orig) (by omega)
      have b := OwnerScratch.keepInput im.data (Nat.le_trans h.input.low im.high) (below fr)
      have write := FirmWrite.written (book := row s p xs 1) b (FirmRule.size auth.1) e
        (arg s p xs len) move
      have yes := (FirmEntered.decision h).mpr ⟨two,orig,auth,live,fit⟩
      exact .inl ⟨yes,_,run,committed h tag yes fr write⟩
    rw [ite_eq_right fit] at run
    exact .inr ⟨fun yes => fit yes.2.2.2.2,denied run fr.trace⟩
  rw [ite_eq_right live] at run
  exact .inr ⟨fun yes => live yes.2.2.2.1,denied run fr.trace⟩

theorem outcome : Receipt s p xs len e keys move := by
  by_cases many : 2 ≤ xs.length
  · cases eq : gate p len xs move s with
    | ok _ t => exact changeBinding h tag eq
    | err c t =>
      have quiet := FirmGate.quiet (accPtr p xs 0) (accPtr p xs 1)
        (OwnerPair.program p xs len) len (UInt64.ofNat xs.length) move s
      change observed (gate p len xs move s) = _ at quiet
      rw [eq] at quiet
      have err : FirmChange.entry p s = .err c t := by
        rw [dispatch h.input.wire h.input.low many tag]
        simp only [Bind.bind,SolanaM.bind,eq]
      refine .inr ⟨?_,denied err quiet⟩
      intro yes
      obtain ⟨two,orig,ready,_⟩ := (FirmEntered.decision h).mp yes
      obtain ⟨_,hit⟩ := (spec h two orig move).iff.mpr ready
      cases (eq.symm.trans hit)
  · refine .inr ⟨?_,denied (small h.input.wire (by omega)) rfl⟩
    intro yes
    have := yes.1
    omega

end Program.FirmOutcome
