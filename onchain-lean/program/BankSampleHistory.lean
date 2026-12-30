import BankSampleProgress

namespace Program.BankSampleHistory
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
open BankSampleProgress

def Later (x : Raw) (ix : Bytes) :=
  read x.data 102 8 < read ix 24 8 ∧ int x 110 8 < RiskWire.signed ix 32 8

theorem history {a f : Raw} {c : RiskWire.Clock} (h : report c a f x ix = true) :
    read ix 136 32 ≠ 0 ∧ (read x.data 118 32 = 0 ∨ Later x ix) := by
  simp only [report,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,bne_iff_ne,decide_eq_true_eq] at h
  exact ⟨h.1.1.1.1.1.1.1.1.2,h.2⟩

theorem words (len : ix.length = 168) (stamp : field x 102 16 = (ix.drop 24).take 16)
    (digest : field x 118 32 = ix.drop 136) :
    read x.data 102 8 = read ix 24 8 ∧ int x 110 8 = RiskWire.signed ix 32 8 ∧
      read x.data 118 32 = read ix 136 32 := by
  have slot := congrArg (List.take 8) stamp
  simp only [field,List.take_take,show min 8 16 = 8 by decide] at slot
  have time := congrArg (List.drop 8) stamp
  simp only [field,List.drop_take,List.drop_drop] at time
  have eq : read x.data 110 8 = read ix 32 8 := congrArg decode time
  refine ⟨congrArg decode slot,by simp only [int,RiskWire.signed,eq],?_⟩
  change decode (field x 118 32) = decode ((ix.drop 136).take 32)
  rw [digest,List.take_of_length_le (by rw [List.length_drop,len];decide)]

theorem observed (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) :
    read (row t p xs 7).data 102 8 = read (message s p xs 168) 24 8 ∧
      int (row t p xs 7) 110 8 = RiskWire.signed (message s p xs 168) 32 8 ∧
      read (row t p xs 7).data 118 32 ≠ 0 := by
  obtain ⟨sel,_,out,event,rule,_⟩ := BankSampleDecision.accepted h cfg n ok
  have size := sel.1
  subst len
  have done := progress h cfg n ok
  obtain ⟨slot,time,digest⟩ := words (BankWire.length ..) done.observation done.digest
  obtain ⟨_,_,terms,_⟩ := (FundSampleHost.host e _ _ _ _ _ _ _ _ _ h.now _ _).mp rule.2.2.2
  exact ⟨slot,time,by rw [digest];exact (history terms).1⟩

end Program.BankSampleHistory
