import BankCashAliases

namespace Program.BankWithdrawalLimit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open BankCashRemaining

theorem tooMany (a : Raw) (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (idle : BankWithdrawalStart.idle a) (busy : ¬ Clear a) (many : 64 < (count-9).toNat) :
    portfolio x n count t = .err 6011 (CollectAllocate.prepare t x) := by
  have no : ¬ count-9 ≤ 64 := fun le => (Nat.not_le.mpr many) (UInt64.le_iff_toNat_le.mp le)
  have stop (ctx cur : Ptr) (u : SvmState) :
      Collect.start ctx cur (count-9) u = .err 6011 u := by
    have bad : SolanaM.require (count-9 <= 64) 6011 u = .err 6011 u := by
      simp [SolanaM.require,no];rfl
    simp only [Collect.start,Bind.bind,SolanaM.bind,bad]
  obtain ⟨cursor,read⟩ :
      ∃ q, AccountView.nextCursor x.tok (CollectAllocate.prepare t x) =
        .ok q (CollectAllocate.prepare t x) := by
    exact ⟨_,(nextCursor_ok_iff ..).mpr ⟨rfl,rfl⟩⟩
  rw [CollectAllocate.branch im idle busy,CollectAllocate.active]
  simp only [Bind.bind,SolanaM.bind,CollectAllocate.allocated,read,stop]

theorem occupied (h : Profile s p xs len r keys true)
    (busy : ¬ Clear (dataRows s p xs).m) (ok : CashSigned.entry p s = .ok () post) :
    Clean xs ∧ xs.length ≤ 73 ∧ BankCashUniqueScan.Distinct xs ∧
    BankWitnessFlag.Full xs 8 (xs.length-9) ∧
    ∃ t u, BankWithdrawalPrefix.Reached s p xs len t ∧
      portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t = .ok () u ∧
      scalar (layout p xs len) (units s p xs len) true u = .ok () post := by
  obtain ⟨fit,wide,t,pre⟩ := passed h.wire h.selector ok
  have sh := checked h.wire (by have := h.room;omega) fit.1 pre
  have f := (admission h fit.1 sh).frame _ pre
  have view := BankWithdrawalRoute.margin h fit.1 pre
  have idle := BankWithdrawalRoute.session h ok
  have scan := BankCashRemaining.outcome h.wire f fit.1 view rfl (w := true) (fun _ => idle)
  rw [BankWithdrawalRoute.route h fit wide pre,BankWithdrawalStart.run] at ok
  by_cases clean : Clean xs
  · rw [dite_eq_left clean] at scan
    have valid : BankCashUniquePass.ValidTail (dataRows s p xs).m xs := by
      apply Classical.byContradiction
      intro invalid
      rw [dite_eq_right (fun h => invalid (h rfl))] at scan
      simp only [Bind.bind,SolanaM.bind,scan] at ok
      contradiction
    rw [dite_eq_left (fun _ => valid),ite_eq_left rfl] at scan
    rw [SetupDispatch.advance _ scan,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨u,op,tail⟩ := ok
    suffices limit : xs.length ≤ 73 by
      have fresh := (valid.resolve_left busy).resolve_left (Nat.not_lt.mpr limit)
      by_cases flag : BankCashUniquePass.flag (dataRows s p xs).m xs = 0
      · rw [ite_eq_left (beq_iff_eq.mpr flag)] at tail
        exact ⟨clean,limit,fresh,(BankCashUniquePass.required busy limit).mp flag,t,u,
          ⟨fit,wide,pre⟩,op,tail⟩
      · rw [ite_eq_right (by simp [flag])] at tail
        contradiction
    apply Nat.le_of_not_gt
    intro too
    have high : 64 < (UInt64.ofNat xs.length-9).toNat := by
      have id : (UInt64.ofNat xs.length).toNat = xs.length := by
        rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.wire.lenLt64]
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by change 9 ≤ _;omega)),
        show (9:Ptr).toNat = 9 by rfl]
      omega
    rw [tooMany _ view idle busy high] at op
    contradiction
  · rw [dite_eq_right clean] at scan
    simp only [Bind.bind,SolanaM.bind,scan] at ok
    contradiction

end Program.BankWithdrawalLimit
