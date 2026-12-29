import BankFundContext

namespace Program.BankFinalPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundingWire FundFinalAdmission FundFinalRoute
open BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len size code mp ap fp xp old : Ptr}
    {xs ys : List SerializedAccSpec} {e e' : Env} {keys keys' : Nat → Key}
    {m a f x : Raw} {c : RiskWire.Clock} {requested : Nat}
open BankFundRuntime BankFinalForm BankFinalize FundFinalInput BankFundContext

/- Resolve the first three error conditions after record admission.
Clock and arithmetic are consulted only after these conditions. -/
def Early (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  BankFundContext.expected (row s p xs 2) (row s p xs 3) (row s p xs 4)
    (BankFinalizeEpoch.request s p xs)

def Admitted (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) (keys : Nat → Key) :=
  Selected xs 16 (message s p xs 16) ∧ BankAlias.Distinct keys xs.length ∧ Allowed e (rows s p xs)

variable (h : Finalizer s p xs 16 e keys) (cfg : Configured s p xs 16)
    (adm : Admitted s p xs e keys)
include h cfg adm

theorem input : Linked s p xs (slots p xs) e (rows s p xs) (message s p xs 16) := by
  obtain ⟨sel,dist,allow⟩ := adm
  have orig := (BankAlias.distinct h.canonical).mpr dist
  have body := BankFinalBody.allowed h.id orig sel.1 allow
  exact BankFinalize.linked (links h sel body) (cfg sel body)

theorem enter :
    let z := slots p xs
    ∃ t, FundCloseInput.Input t (AccountView.dataPtr z.m) (AccountView.dataPtr z.a)
      (AccountView.dataPtr z.f) (AccountView.dataPtr z.x)
      (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4) e.clock ∧
      traceOf t = traceOf s ∧ (t.readU64 (z.msg+8)).toNat = BankFinalizeEpoch.request s p xs ∧
      Fund.entry p s = step z (t.readU64 (z.msg+8)) t := by
  have link := input h cfg adm
  have check := admission link
  obtain ⟨t,first⟩ := check.iff.mpr adm.2.2
  have fr := check.frame t first
  have img := inputs link adm.2.2 fr
  have afterMsg := FundEvent.move link.bytes (fun j lo _ => fr.keep j (Nat.le_trans link.msg lo))
  refine ⟨t,img,fr.trace,read64 afterMsg 8 (by rw [link.len];decide),?_⟩
  rw [FundFinalRoute.route link.serialized link.count link.len link.head link.bytes]
  simp only [execute,Bind.bind,SolanaM.bind,first]
  rfl

theorem refused (bad : Early s p xs = some code) :
    ∃ t, Fund.entry p s = .err code t ∧ traceOf t = traceOf s ∧
      OwnerReceipt.visible s (Fund.entry p s) = s := by
  obtain ⟨t,im,trace,epoch,eq⟩ := enter h cfg adm
  unfold Early at bad
  unfold step at eq
  rw [BankFundContext.branch im.data,epoch,bad] at eq
  refine ⟨t,eq,trace,?_⟩
  rw [eq]
  rfl

end Program.BankFinalPrefix
