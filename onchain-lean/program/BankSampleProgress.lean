import BankSampleWords

namespace Program.BankSampleProgress
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt
open FundSampleData FundSampleHost FundingWire
variable {x : Raw} {ix : Bytes} {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}

def expected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  UInt64.ofNat (read (message s p xs 168) 16 8)

structure Progress (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Prop where
  requested : expected s p xs = word (row s p xs 7) 50
  advanced : (word (row t p xs 7) 50).toNat = (expected s p xs).toNat + 1
  accepted : int (row t p xs 7) 58 8 = e.clock.time
  retained : (row t p xs 7).data.take 50 = (row s p xs 7).data.take 50
  observation : field (row t p xs 7) 102 16 = ((message s p xs 168).drop 24).take 16
  digest : field (row t p xs 7) 118 32 = (message s p xs 168).drop 136

theorem previous {a f : Raw} {c : RiskWire.Clock} (h : report c a f x ix = true) :
    UInt64.ofNat (read ix 16 8) = word x 50 := by
  simp only [report,Bool.and_eq_true,beq_iff_eq,and_assoc] at h
  exact congrArg UInt64.ofNat h.2.1

theorem progressAt {out : Raw} {event : Bytes}
    (time : s.unixTimestamp.toBitVec.toInt = e.clock.time)
    (positive : 0 ≤ e.clock.time)
    (width : (row s p xs 7).data.length = 150)
    (rule : Rule s p xs 168 e out event) (result : Result s t p xs out event len) : Progress s t p xs e := by
  obtain ⟨_,_,terms,price,y,seq,plan,post,_⟩ :=
    (FundSampleHost.host e _ _ _ _ _ _ _ _ _ time _ _).mp rule.2.2.2
  have prev : expected s p xs = word (row s p xs 7) 50 := previous terms
  have len : (message s p xs 168).length = 168 := BankWire.length ..
  obtain ⟨tail,step,date,ob,digest⟩ := BankSampleWords.fields width len
    (post := row t p xs 7) (seq := seq) (price := price) (y := y) (now := s.unixTimestamp)
    (result.accumulator.trans (congrArg Raw.data post.symm))
  refine ⟨prev,?_,?_,tail,ob,digest⟩
  · rw [step,prev]
    exact BankSampleWords.increment plan.2.2.2
  · have bound := FundSampleGuard.unsigned time positive
    apply BankSlices.clock positive (by omega)
    rw [← time,(GovernRenew.bits _).1]
    exact date

theorem progress (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) : Progress s t p xs e := by
  obtain ⟨sel,dist,out,event,rule,result⟩ := BankSampleDecision.accepted h cfg n ok
  have size := sel.1
  subst len
  have body := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) n rule.1 rule.2.1
  have input := images h n body
  exact progressAt h.now h.positive input.xs rule result

end Program.BankSampleProgress
