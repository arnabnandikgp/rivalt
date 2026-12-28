import CollectSlot

namespace Program.CollectGroup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot

/-! Model the four unrolled preparations with a bounded loop.
The first market in every nonempty later group is compared with
the preceding group's last market. -/
def ordered (p : Ptr) (i : Nat) : SolanaM Unit := do
  if i != 0 then
    SolanaM.require ((← loadU32 (p-96) 0) < (← loadU32 p 0)) 6012

def block (ctx p r n : Ptr) (i : Nat) : Nat → SolanaM Unit
  | 0 => pure ()
  | k+1 => if n ≤ UInt64.ofNat i then pure () else do
    ordered p i
    Collect.prepare ctx p r
    block ctx (p+96) (r+80) n (i+1) k

theorem unit (op : SolanaM Unit) : (op >>= fun _ => pure ()) = op := by
  funext s
  simp only [Bind.bind,SolanaM.bind]
  cases op s <;> rfl

theorem later (p : Ptr) (i : Nat) :
    ordered p (i+1) = (do
      SolanaM.require ((← loadU32 (p-96) 0) < (← loadU32 p 0)) 6012 : SolanaM Unit) := by
  simp [ordered]

theorem four (ctx p r n : Ptr) (i : Nat) (small : i < 16) :
    Collect.plan4 ctx p r n (UInt64.ofNat i) = block ctx p r n i 4 := by
  have zero : (UInt64.ofNat i != 0) = (i != 0) := by
    rw [Bool.eq_iff_iff,bne_iff_ne,bne_iff_ne,Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),UInt64.toNat_zero]
  simp only [Collect.plan4,block,later,unit,UInt64.add_sub_cancel,
    loadU32,UInt64.add_zero,UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,zero]
  simp only [UInt64.add_assoc,show (96:Ptr)+96 = 192 by rfl,show (192:Ptr)+96 = 288 by rfl,
    show (80:Ptr)+80 = 160 by rfl,show (160:Ptr)+80 = 240 by rfl,
    show (1:Ptr)+1 = 2 by rfl,show (2:Ptr)+1 = 3 by rfl]
  split
  · rfl
  · by_cases h : (i != 0) = true
    · simp only [ordered,h,ite_true,loadU32,UInt64.add_zero,GovernRole.assoc]
    · simp only [ordered,h,Bool.false_eq_true,ite_false,CreateInvoke.pureBind,GovernRole.assoc]

end Program.CollectGroup
