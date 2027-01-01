import MakerQuoteSigned

namespace Program.MakerQuoteOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare Select update)
open MakerQuoteBank (Context)
open MakerWire (row)
open MakerDynamic (data)
open BankWire (message)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}
variable (h : Context s p xs len e keys)
open MakerQuoteSigned (Expected decision)
open MakerQuoteReply (Returned)
variable {bs : Bytes} {code : Ptr}

def Denied (s : SvmState) (p : Ptr) :=
  ∃ code post, MakerQuote.entry p s = .err code post ∧ traceOf post = traceOf s ∧
    OwnerReceipt.visible s (MakerQuote.entry p s) = s

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) :=
  (∃ bs post, Expected s p xs len e keys bs ∧ MakerQuote.entry p s = .ok () post ∧ Returned s post bs)
  ∨ ((∀ bs, ¬Expected s p xs len e keys bs) ∧ Denied s p)

theorem denied (err : MakerQuote.entry p s = .err code t) (quiet : traceOf t = traceOf s) :
    Denied s p := ⟨code,t,err,quiet,by rw [err];rfl⟩

include h

theorem entered (many : 2 ≤ xs.length) (tag : Select s p len xs)
    (ok : gate p len xs s = .ok () t) : Receipt s p xs len e keys := by
  obtain ⟨two,orig,id⟩ := MakerQuoteBank.original h ok
  have check := MakerQuoteAccess.spec h two orig
  have ready := check.iff.mp ⟨t,ok⟩
  have frame := check.frame _ ok
  have im := MakerQuoteAccess.inputs h two orig frame ready
  have run : MakerQuote.entry p s = update p xs t :=
    (MakerQuoteRoute.dispatch h.input.wire h.input.low many tag).trans (MakerClock.bind ok _)
  rcases MakerQuoteRead.complete im with ⟨status,post,hit,out⟩ | ⟨c,fault,bad,quiet⟩
  · exact .inl ⟨_,post,(decision h).mpr ⟨two,orig,tag,ready,status,rfl⟩,run.trans hit,
      MakerQuoteClock.returned frame id out⟩
  · refine .inr ⟨?_,denied (run.trans bad) (quiet.trans frame.trace)⟩
    intro bs yes
    cases (fault.symm.trans ((decision h).mp yes).2.2.2.2.1)

theorem outcome : Receipt s p xs len e keys := by
  by_cases many : 2 ≤ xs.length
  · by_cases tag : Select s p len xs
    · cases eq : gate p len xs s with
      | ok _ t => exact entered h many tag eq
      | err c t =>
        have quiet := MakerQuoteBank.quiet p len xs s
        rw [eq] at quiet
        have err : MakerQuote.entry p s = .err c t := by
          rw [MakerQuoteRoute.dispatch h.input.wire h.input.low many tag]
          simp only [Bind.bind,SolanaM.bind,eq]
        refine .inr ⟨?_,denied err quiet⟩
        intro bs yes
        obtain ⟨two,orig,_,ready,_⟩ := (decision h).mp yes
        obtain ⟨_,hit⟩ := (MakerQuoteAccess.spec h two orig).iff.mpr ready
        cases (eq.symm.trans hit)
    obtain ⟨_,err⟩ := MakerQuoteRoute.wrong h.input.wire h.input.low many tag
    exact .inr ⟨fun _ yes => tag ((decision h).mp yes).2.2.1,denied err rfl⟩
  · refine .inr ⟨?_,denied (MakerQuoteRoute.small h.input.wire (by omega)) rfl⟩
    intro bs yes
    have := ((decision h).mp yes).1
    omega

end Program.MakerQuoteOutcome
