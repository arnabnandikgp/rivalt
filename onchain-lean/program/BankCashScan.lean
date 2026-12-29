import BankCashWire

namespace Program.BankCashScan
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}

theorem writable : ∀ i : UInt8, ((i &&& 0xfa) != 2) = false ↔
    i = 2 ∨ i = 3 ∨ i = 6 ∨ i = 7 := by decide

theorem scan (cursor n : Ptr) (s : SvmState) :
    CashSigned.scan cursor n s = .err 2040 s ∨
    ∃ q, CashSigned.scan cursor n s = .ok q s := by
  rw [CashSigned.scan]
  split
  · exact .inr ⟨_,rfl⟩
  next h =>
    obtain ⟨q,step⟩ : ∃ q, AccountView.nextCursor cursor s = .ok q s := by
      simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
      split <;> exact ⟨_,rfl⟩
    simp only [Bind.bind,SolanaM.bind,step,rawLoadU8,SolanaM.require]
    by_cases good : ((s.readU8 q &&& 0xfa) != 2) = true
    · simp only [ite_eq_left good]
      exact scan q (n-1) s
    · simp only [ite_eq_right good]
      exact .inl rfl
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  rw [UInt64.toNat_sub_of_le,show (1:Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)

theorem deposit (x : Slots) (n : Ptr) (s : SvmState) :
    CashSigned.remaining x.m x.tok n false s = .err 2040 s ∨
    CashSigned.remaining x.m x.tok n false s = .ok 0 s := by
  rw [CashSigned.remaining]
  by_cases nine : n = 9
  · subst n;exact .inr rfl
  have ne : (n != 9) = true := bne_iff_ne.mpr nine
  simp only [ne,ite_true,Bool.false_eq_true,ite_false,Bind.bind,SolanaM.bind,pure,SolanaM.pure]
  rcases scan x.tok (n-9) s with bad|⟨q,good⟩
  · rw [bad];exact .inl rfl
  · rw [good];exact .inr rfl

theorem move (x : Slots) (amount count : Ptr) (w : Bool) (extra : Ptr) :
    Cash.move x.o x.d x.m x.l x.mint x.auth x.v x.w x.tok x.pid amount count w extra =
    (do
      CashWitness.choose x amount count w
      if extra == 0 then CashRoute.scalar x amount w else SolanaM.require false 6028 : SolanaM Unit) := by
  have branch (test : Prop) [Decidable test] (a b : SolanaM Unit) (k : Unit → SolanaM Unit) :
      ((if test then a else b) >>= k) = (if test then a >>= k else b >>= k) := by
    by_cases h : test <;> simp [h]
  cases w <;> by_cases eq : extra = 0 <;> simp only [Cash.move,CashWitness.choose,CashRoute.portfolio,branch,CashRoute.scalar,
    checkTokens,CashRoute.complete,CashTail.tail,CashFields.movement,CashPlan.delta,CashPlan.expected,
    CashRoute.transfer,beq_iff_eq,eq,beq_self_eq_true,Bool.false_eq_true,ite_false,ite_true,GovernRole.assoc] <;> rfl

theorem amount (h : BankObserved.Input s p xs len) (wide : 16 ≤ len.toNat)
    (f : Frame s t used) :
    t.readU64 (OwnerPair.message p xs+8) = CashDecoded.amount (args s p xs len) := by
  obtain ⟨lo,im,_⟩ := BankLayout.instruction h.wire h.low
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  have part := FundChunk.part im 0 16 (by omega)
  rw [List.drop_zero,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at part
  have data := OwnerScratch.keepInput part lo (below f)
  rw [CashDecoded.amount,args,← OwnerImage.read64 data 8 (by rw [List.length_take];omega),
    UInt64.ofNat_toNat]
  rfl

end Program.BankCashScan
