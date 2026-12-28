import FundSampleData

namespace Program.FundSampleHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData

def Reporter (c : RiskWire.Clock) (r m role : Raw) :=
  r.signer = true ∧ key role 42 = r.account.key ∧ field role 74 4 = field m 42 4 ∧
    byte role 78 = 1 ∧ byte role 87 = 1 ∧ c.time < int role 79 8

def Guard (c : RiskWire.Clock) (a f x : Raw) :=
  FundContext.start a f ≤ c.time ∧ ((acc x).seq = 0 ∨ (acc x).accepted < c.time)

def Plan (c : RiskWire.Clock) (a f x : Raw) (ix : Bytes) (p : Quotient) (y : Int × Nat) (seq : UInt64) :=
  premium (FundFields.decodeDepth a f ix) = some p ∧ Guard c a f x ∧
  through (config f) (FundContext.start a f) c.time (acc x) = some y ∧
  Transfer.next (acc x).seq = some seq

def Predicted (c : RiskWire.Clock) (r m a f x : Raw) (ix : Bytes) (now : UInt64)
    (post : Raw) (log : Bytes) :=
  ∃ p y seq, Plan c a f x ix p y seq ∧
    updated x ix seq now p y = post ∧ event r m a f x ix seq c p y = log

variable {c : RiskWire.Clock} {r m a f x : Raw} {ix : Bytes} {now seq : UInt64}
    {p : Quotient} {y : Int × Nat}

theorem positive (ok : premium (FundFields.decodeDepth a f ix) = some p) :
    0 < int a 135 16 := by
  have pos := ((FundDepth.equivalence ..).mp ok).1.1.1
  simp only [FundFields.decodeDepth] at pos
  omega

theorem sequence (ok : Transfer.next (acc x).seq = some seq) :
    seq = (acc x).seq+1 := by
  unfold Transfer.next at ok
  split at ok <;> simp at ok
  exact ok.symm

theorem unique {p' : Quotient} {y' : Int × Nat} {seq' : UInt64}
    (a0 : Plan c a f x ix p y seq) (b : Plan c a f x ix p' y' seq') :
    p = p' ∧ y = y' ∧ seq = seq' :=
  ⟨Option.some.inj (a0.1.symm.trans b.1),Option.some.inj (a0.2.2.1.symm.trans b.2.2.1),
    Option.some.inj (a0.2.2.2.symm.trans b.2.2.2)⟩

theorem host (e : Env) (r m st role a f x : Raw) (ix : Bytes) (now : UInt64)
    (clock : now.toBitVec.toInt = e.clock.time) (post : Raw) (log : Bytes) :
    sample e r m st role a f x ix = some (post,log) ↔
    Reporter e.clock r m role ∧ FundReportInput.Current m st a ∧ report e.clock a f x ix = true ∧
      Predicted e.clock r m a f x ix now post log := by
  have stamp : enc 8 e.clock.time = encode 8 now.toNat := by
    rw [enc,← clock,show (256:Int)^8 = 2^64 by rfl,(GovernRenew.bits now).1]
  simp [sample,guard,Option.bind_eq_some_iff,Prod.exists,stamp,-List.append_assoc,-List.cons_append]
  constructor
  · rintro ⟨conditions,p,hp,check,i,j,hy,k,hk,rfl,rfl⟩
    refine ⟨?_,?_,?_,p,(i,j),k,⟨hp,?_,hy,hk⟩,?_,?_⟩
    · unfold Reporter;grind
    · unfold FundReportInput.Current;grind
    · grind
    · unfold Guard FundContext.start;grind
    · rfl
    · unfold event
      simp only [stamp,List.cons_append,List.nil_append]
  · rintro ⟨sign,current,valid,p,⟨i,j⟩,k,⟨hp,w,hy,hk⟩,rfl,rfl⟩
    have pos := positive hp
    have bound := (FundPremium.bounded hp).1
    refine ⟨?_,p,hp,?_,i,j,hy,k,hk,?_,?_⟩
    · unfold Reporter at sign
      unfold FundReportInput.Current at current
      grind
    · unfold Guard FundContext.start at w
      grind
    · rfl
    · unfold event
      simp only [stamp,List.cons_append,List.nil_append]

end Program.FundSampleHost
