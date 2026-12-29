import BankFinalSigned
import BankSampleInterval
import BankFinalCodes
import BankSampleCodes

namespace Program.BankEpochEffects
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}

open BankActivationResult

theorem sample (h : BankSampleAccess.Runtime s p xs len e keys) (cfg : BankSampleAccess.Configured s p xs len)
    (sel : (message s p xs len).take 8 = FundSampleRoute.tag) (ok : FundWire.entry p s = .ok () t) :
    BankSampleProgress.Progress s t p xs e ∧
    BankSampleInterval.Applied (row s p xs 7) (row t p xs 7) (row s p xs 6) e.clock.time ∧
    ∃ quote, Epoch.premium (FundFields.decodeDepth (row s p xs 5) (row s p xs 6)
      (FundingWire.arguments (message s p xs len))) = some quote ∧
      (FundingWire.acc (row t p xs 7)).rate = quote.ticks ∧ quote.remainder.natAbs < quote.denominator := by
  obtain ⟨⟨_,fits,dist,_⟩,_,_,rule,_,result⟩ := BankSampleSigned.accepted h cfg sel ok
  have b := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) fits.1 rule.1 rule.2.1
  have width : (row s p xs 7).data.length = 150 := BankTable.size.trans b.accumulator.width
  have progress := BankSampleProgress.progressAt h.now h.positive width rule result
  rw [← BankSampleAccess.payload h sel fits]
  exact ⟨progress,BankSampleInterval.appliedAt h.now progress width rule result⟩

theorem sampleCode (h : BankSampleAccess.Runtime s p xs len e keys)
    (cfg : BankSampleAccess.Configured s p xs len)
    (sel : (message s p xs len).take 8 = FundSampleRoute.tag) (fits : BankSampleLayout.Fits xs len)
    (dist : BankAlias.Distinct keys xs.length)
    (allow : FundSampleAdmission.Allowed e (BankSampleForm.inputRows s p xs))
    (role : Governance.role e (row s p xs 1) (row s p xs 4) = true) :
    outcome (FundWire.entry p s) = BankSampleCodes.expected s p xs e := by
  have b := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) fits.1 allow role
  rw [BankSampleLayout.route h.serialized sel fits]
  exact BankSampleAuth.runAt (BankSampleAccess.link h sel fits b (cfg fits b)) allow role

theorem finalCode (h : BankFinalAccess.Runtime s p xs len e keys)
    (cfg : BankFinalAccess.Configured s p xs len)
    (sel : (message s p xs len).take 8 = FundFinalRoute.tag) (fits : BankFinalLayout.Fits xs len)
    (dist : BankAlias.Distinct keys xs.length)
    (allow : FundFinalAdmission.Allowed e (BankFinalize.rows s p xs)) :
    outcome (FundWire.entry p s) = BankFinalCodes.expected s p xs e := by
  have b := BankFinalBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) fits.1 allow
  have link := BankFinalAccess.link h sel fits b (cfg fits b)
  have check := FundFinalInput.admission link
  obtain ⟨t,first⟩ := check.iff.mpr allow
  have fr := check.frame t first
  have im := FundFinalInput.inputs link allow fr
  have afterMsg := FundEvent.move link.bytes (fun j lo _ => fr.keep j (Nat.le_trans link.msg lo))
  let z := FundFinalRoute.slots p xs len
  have epoch : (t.readU64 (z.msg+8)).toNat = BankFinalizeEpoch.request s p xs :=
    read64 afterMsg 8 (by rw [link.len];decide)
  have eq : FundWire.entry p s = FundFinalRoute.step z (t.readU64 (z.msg+8)) t := by
    rw [BankFinalLayout.route h.serialized sel fits]
    simp only [FundFinalRoute.execute,Bind.bind,SolanaM.bind,first]
    rfl
  unfold FundFinalRoute.step at eq
  rw [BankFundContext.branch im.data,epoch] at eq
  unfold BankFinalCodes.expected BankFinalPrefix.Early
  rw [eq]
  dsimp only [BankFinalize.rows]
  cases check : BankFundContext.expected (row s p xs 2) (row s p xs 3) (row s p xs 4)
      (BankFinalizeEpoch.request s p xs) with
  | some => rfl
  | none =>
    obtain ⟨ready,same⟩ := BankFundContext.ready.mp check
    exact BankStageCode.run im ready (epoch.trans same)

end Program.BankEpochEffects
