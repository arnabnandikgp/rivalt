import BankSampleForm

namespace Program.BankSampleBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm

theorem reporter {clock : Ptr} {z : Slots} (ok : signer z clock s = .ok () t) :
    s.mem z.r = ABI.nonDupMarker ∧ Checked s z.b z.pid 88 := by
  simp only [signer,Fund.reporter,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff] at ok
  obtain ⟨a,⟨marker,e1⟩,b,⟨_,e2⟩,_,head,_⟩ := ok
  subst b a
  exact ⟨marker,(BankObserved.header head).1⟩

theorem required (h : BankObserved.Input s p xs len) (n : xs.length = 8)
    (run : FundSampleClock.Runtime s e) (ok : execute (slots p xs len) s = .ok () t) :
    Body xs (receiver s p xs len) := by
  obtain ⟨endAt,early,tail⟩ := (splitRun ..).mp ok
  simp only [FundSampleAdmission.admit,bind_ok_iff,OwnerContext.one] at early
  obtain ⟨u,dom,v,mk,w,snap,last⟩ := early
  have space := run.room
  obtain ⟨dc,f⟩ := BankObservationInputs.domain (by omega) dom
  obtain ⟨mc,⟨_,g,sc⟩,second⟩ := BankActiveFront.market (by have := f.level;omega) mk
  have both := compose f second
  obtain ⟨ac,k⟩ := BankFundReads.snapshot (by have := both.level;omega) snap
  have third := compose both k
  obtain ⟨fc,xc⟩ := BankFundReads.accounts last
  have fourth := BankSampleScratch.accounts (by have := third.level;omega) last
  have rd := FundSampleClock.read run (compose third fourth)
  obtain ⟨_,sign,_⟩ := (stampedRun _ _ rd.ok).mp tail
  obtain ⟨mark,rc⟩ := reporter sign
  exact ⟨BankDescriptor.original h (by omega) rd.frame mark,
    BankDescriptor.passed h (by omega) (initial s) dc,BankDescriptor.passed h (by omega) f mc,
    BankDescriptor.passed h (by omega) (compose f g) sc,BankDescriptor.passed h (by omega) rd.frame rc,
    BankDescriptor.passed h (by omega) both ac,BankDescriptor.passed h (by omega) third fc,
    BankDescriptor.passed h (by omega) third xc⟩

theorem allowed (id : BankWire.program s p xs len = e.runtime.clearing)
    (orig : Unique xs) (n : xs.length = 8) (ok : Allowed e (inputRows s p xs))
    (auth : Governance.role e (row s p xs 1) (row s p xs 4) = true) :
    Body xs (receiver s p xs len) := by
  obtain ⟨dom,⟨mk,st⟩,⟨snap,_⟩,⟨cfg,acc,_⟩⟩ := ok
  simp only [inputRows,Governance.domain,Governance.market,Governance.risk,Governance.state,
    Governance.role,Observation.funding,Bool.and_eq_true,GovernContract.record_iff,and_assoc]
    at dom mk st auth snap cfg acc
  exact ⟨orig 0 (by omega),BankContractBody.field id orig (by omega) dom,
    BankContractBody.field id orig (by omega) mk.1,BankContractBody.field id orig (by omega) st.1,
    BankContractBody.field id orig (by omega) auth.1,BankContractBody.field id orig (by omega) snap.1,
    BankContractBody.field id orig (by omega) cfg.1,BankContractBody.field id orig (by omega) acc⟩

end Program.BankSampleBody
