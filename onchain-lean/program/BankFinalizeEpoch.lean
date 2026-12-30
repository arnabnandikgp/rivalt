import BankFinalizeWords

namespace Program.BankFinalizeEpoch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}

def request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  read (message s p xs 16) 8 8

structure Progress (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  input : request s p xs = read (row s p xs 2).data 197 8
  risk : read (row t p xs 2).data 197 8 = request s p xs + 1
  accumulator : read (row t p xs 4).data 42 8 = request s p xs + 1
  cleared : read (row t p xs 4).data 50 52 = 0
  previous : (row t p xs 4).data.drop 102 = (row s p xs 4).data.drop 102
  counter : (word (row t p xs 2) 230).toNat = (word (row s p xs 2) 230).toNat + 1
  price : (row t p xs 2).data.take 181 = (row s p xs 2).data.take 181
  policy : read (row t p xs 2).data 213 17 = read (row s p xs 2).data 213 17
  holds : (row t p xs 2).data.drop 238 = (row s p xs 2).data.drop 238

theorem progressAt {len : Ptr} {post : FundingWire.Final}
    (link : FundFinalInput.Linked s p xs (slots p xs len) e (rows s p xs) (message s p xs 16) len)
    (host : FundFinalWire.Host e (message s p xs 16) (rows s p xs) post)
    (result : BankFinalizeResult.Result s t p xs post len) : BankFinalizeEpoch.Progress s t p xs := by
  obtain ⟨_,valid,output⟩ := (FundFinalWire.host link.head link.len e (rows s p xs) link.cfg post).mp host
  obtain ⟨ready,done⟩ := (FundFinish.host link.cfg).mpr ⟨valid,output⟩
  obtain ⟨requested,epoch⟩ := BankFinalizeWords.epoch link.cfg ready done link.im.asize
  obtain ⟨price,policy,inc,holds,previous,acc,clear⟩ :=
    FundingWire.epochFrame done link.im.asize link.im.xs
  refine ⟨requested,by rw [result.risk];exact epoch,by rw [result.accumulator];exact acc,
    by rw [result.accumulator];exact clear,by rw [result.accumulator];exact previous,
    ?_,by rw [result.risk];exact price,by rw [result.risk];exact policy,
    by rw [result.risk];exact holds⟩
  rw [word,result.risk]
  exact inc

theorem progress (h : BankFinalize.Input s p xs e) (cfg : FundConfig.Valid (row s p xs 3))
    (ok : Fund.entry p s = .ok () t) : Progress s t p xs := by
  obtain ⟨post,host,result⟩ := BankFinalizeResult.committed h cfg ok
  have link := linked h cfg
  exact progressAt link host result

theorem obsolete (prev : Progress s t p xs)
    (g : BankFinalize.Input u q ys e') (cfg : FundConfig.Valid (row u q ys 3))
    (risk : (row u q ys 2).data = (row t p xs 2).data)
    (old : request u q ys = request s p xs) :
    ∃ code scratch, Fund.entry q u = .err code scratch ∧ OwnerReceipt.visible u (Fund.entry q u) = u := by
  apply BankShape.rollback
  rintro ⟨v,ok⟩
  have same := (progress g cfg ok).input
  rw [old,risk,prev.risk] at same
  omega

end Program.BankFinalizeEpoch
