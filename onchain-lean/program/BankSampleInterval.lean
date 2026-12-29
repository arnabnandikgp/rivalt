import BankSampleValue

namespace Program.BankSampleInterval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleForm BankSampleRuntime
open BankSampleDecision BankSampleProgress FundSampleData FundSampleHost FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {post x a f : Raw} {ix : Bytes}
    {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}

def amount (x : Raw) := ((acc x).integral,(acc x).covered)

structure Applied (x post f : Raw) (time : Int) : Prop where
  next : (acc post).seq.toNat = (acc x).seq.toNat + 1
  accepted : (acc post).accepted = time
  bounded : (acc post).rate.natAbs ≤ 10^21
  measured : amount post = FundInterval.total (config f) time (acc x)
  coverage : (acc post).covered ≤ (config f).seconds
  integral : (acc post).integral.natAbs ≤ 10^21 * (acc post).covered

theorem appliedAt {out : Raw} {event : Bytes}
    (time : s.unixTimestamp.toBitVec.toInt = e.clock.time)
    (prev : Progress s t p xs e)
    (width : (row s p xs 7).data.length = 150)
    (rule : Rule s p xs 168 e out event) (result : Result s t p xs out event len) :
    Applied (row s p xs 7) (row t p xs 7) (row s p xs 6) e.clock.time ∧
    ∃ quote, Epoch.premium (FundFields.decodeDepth (row s p xs 5) (row s p xs 6)
      (message s p xs 168)) = some quote ∧ (acc (row t p xs 7)).rate = quote.ticks ∧
      quote.remainder.natAbs < quote.denominator := by
  obtain ⟨_,_,_,price,y,seq,plan,post,_⟩ :=
    (FundSampleHost.host e _ _ _ _ _ _ _ _ _ time _ _).mp rule.2.2.2
  have len : (message s p xs 168).length = 168 := BankWire.length ..
  obtain ⟨rate,area,coverage⟩ := BankSampleValue.values width len plan
    (post := row t p xs 7) (result.accumulator.trans (congrArg Raw.data post.symm))
  have limit := FundPremium.bounded plan.1
  have total := (FundInterval.host ..).mp plan.2.2.1
  have bound := FundInterval.bound plan.2.2.1
  refine ⟨⟨?_,prev.accepted,by rw [rate];exact limit.1,?_,
    by rw [coverage];exact bound.2,by rw [coverage,area];exact bound.1⟩,price,plan.1,rate,limit.2⟩
  · exact prev.advanced.trans (congrArg (fun x : UInt64 => x.toNat+1) prev.requested)
  · rw [amount,area,coverage]
    exact total.2.symm

theorem applied (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) :
    Applied (row s p xs 7) (row t p xs 7) (row s p xs 6) e.clock.time ∧
    ∃ quote, Epoch.premium (FundFields.decodeDepth (row s p xs 5) (row s p xs 6)
      (message s p xs 168)) = some quote ∧ (acc (row t p xs 7)).rate = quote.ticks ∧
      quote.remainder.natAbs < quote.denominator := by
  obtain ⟨sel,dist,out,event,rule,result⟩ := BankSampleDecision.accepted h cfg n ok
  have size := sel.1
  subst len
  have body := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) n rule.1 rule.2.1
  have input := images h n body
  exact appliedAt h.now (progress h cfg n ok) input.xs rule result

theorem initial {time : Int} (ok : Applied x post f time) (first : (acc x).seq = 0) :
    amount post = (0,0) := by rw [ok.measured,FundInterval.total,ite_eq_left first]

end Program.BankSampleInterval
