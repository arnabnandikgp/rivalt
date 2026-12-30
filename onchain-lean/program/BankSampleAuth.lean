import BankReportRole

namespace Program.BankSampleAuth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
open BankSampleForm BankSampleRuntime BankSampleLink FundSampleClock
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}

theorem signerCode {p : Slots} {y : Rows} (h : Images s p e y)
    (run : FundSampleClock.Runtime s e) (rd : FundSampleClock.Read s t e)
    (ans : Answer t p e y) (ok : Governance.role e y.d y.b = true) :
    outcome (signer p (ptr t) (stamped t)) = BankReportRole.expected e.clock y.r y.m y.b := by
  have fr := rd.frame
  have sp := fr.level
  have room := run.room
  have view : FundReporter.View (stamped t) p.r p.d p.m p.b p.pid (ptr t) e y.r y.d y.m y.b :=
    ⟨(fr.keep p.r h.high).trans h.marker,
    by rw [SvmState.readU8,fr.keep _ h.flag];exact h.signed,
    keyAfter h.reporter fr,keyAfter h.d.info.address fr,after h.m fr,after h.b fr,keyAfter h.id fr,
    h.bs,h.ms,by omega,ans,rd.value,by rw [rd.level];exact Nat.le_refl _,rd.fit,run.positive⟩
  exact BankReportRole.checked view ok

def expected (e : Env) (y : Rows) (ix : Bytes) :=
  (BankReportRole.expected e.clock y.r y.m y.b).or
    (BankSampleStep.expected e.clock y.m y.st y.a y.f y.x ix)

theorem runAt {len : Ptr} {a : Slots} {y : Rows} {ix : Bytes}
    (h : FundSampleInput.Linked s p xs a e y ix len)
    (allowed : Allowed e y) (ok : Governance.role e y.d y.b = true) :
    outcome (execute a s) = expected e y ix := by
  have first := FundSampleInput.admission h
  obtain ⟨t,check⟩ := first.iff.mpr allowed
  have rd := FundSampleClock.read h.runtime (first.frame t check)
  have second := signerSpec h.im h.runtime rd (h.role t check)
  unfold execute expected
  apply BankGateCode.read check
  have eq : checkClock a t = (signer a (ptr t) >>= fun _ => step a (ptr t)) (stamped t) :=
    readThen (fun clk => signer a clk >>= fun _ => step a clk) rd.ok
  change outcome (checkClock a t) = _
  rw [eq]
  apply BankFundOutcome.carry (signerCode h.im h.runtime rd (h.role t check) ok)
  intro v sign
  exact BankSampleStep.run (FundSampleInput.inputs h allowed rd (second.frame v sign)).1

theorem run {a : Slots} {y : Rows} {ix : Bytes}
    (h : FundSampleInput.Linked s p xs a e y ix)
    (allowed : Allowed e y) (ok : Governance.role e y.d y.b = true) :
    outcome (Fund.entry p s) = expected e y ix := by
  rw [route h.serialized h.count h.len h.head h.bytes,h.atSlots]
  exact runAt h allowed ok

end Program.BankSampleAuth
