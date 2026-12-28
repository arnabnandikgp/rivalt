import CollectBridge
import CreateStore

namespace Program.CollectCopy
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
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset
open CashAccountsRead
open CollectAllocate
open CollectBoot CollectBudgetPass CollectBefore
open CollectCharge CollectDistribution

/-! Every row copies the three settled fields, including rows
with no payment. The rest of the complete margin image is preserved. -/
def body (x : Row) := Cross.enc 16 (settled x).checkpoint ++
  Cross.enc 16 (settled x).trading ++ Cross.enc 16 (settled x).funding

variable {s t : SvmState} {r p ctx l : Ptr} {x : Row} {i : Nat} {m : Raw}

theorem bytes (data : SlotData s r x) (fit : r.toNat+48 ≤ 2^64) :
    BytesAt s r (body x) := by
  have a : (r+16).toNat = r.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have b : (r+32).toNat = r.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have c := WideMemory.bytes s r (by unfold Fits;omega)
  have d := WideMemory.bytes s (r+16) (by unfold Fits;omega)
  have e := WideMemory.bytes s (r+32) (by unfold Fits;omega)
  rw [data.checkpoint] at c
  rw [data.trade] at d
  rw [data.funding] at e
  have one := Output.join (n := 16) (width ..) c.data d.data
  exact ⟨by simp only [body,Cross.enc,List.length_append,width];omega,
    Output.join (n := 32) (by simp [Cross.enc,width]) one e.data⟩

theorem copy (data : SlotData s r x) (margin : BytesAt s p m.data)
    (room : 154+96*i+76 ≤ m.data.length) (sep : r.toNat+48 ≤ p.toNat) :
    ∃ t, memcpy (slot p i + 28) r 48 s = .ok () t ∧
      StoreImage.Updated s t p (Cross.updateSlot m i (settled x)).data ∧ t.stackSp = s.stackSp := by
  have fit := margin.fits
  have im := bytes data (by omega)
  have len : (body x).length = 48 := by simp [body,Cross.enc,width]
  obtain ⟨ok,out⟩ := CreateStore.copy margin im (154+96*i+28) 48 len (by decide)
    (by change _ + 48 ≤ _;omega) (.inr (by omega))
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at ok out
  exact ⟨_,ok,out,rfl⟩

theorem free (zero : value s (r+48) = 0) (ctx p rSlot : Ptr) :
    Collect.applyRow ctx rSlot r p s = memcpy (rSlot+28) r 48 s := by
  simp only [Collect.applyRow,Bind.bind,SolanaM.bind,WideOperation.zero,zero,
    decide_true,Bool.not_true,Bool.false_eq_true,ite_false]

theorem pay (pos : 0 < value s (r+48)) (ctx p rSlot : Ptr) :
    Collect.applyRow ctx rSlot r p s =
      (Collect.credit ctx rSlot r p >>= fun _ => memcpy (rSlot+28) r 48) s := by
  simp only [Collect.applyRow,Bind.bind,SolanaM.bind,WideOperation.zero,
    decide_eq_false (Nat.ne_of_gt pos),Bool.not_false,ite_true]

theorem zero (data : SlotData s r x) (flat : due x = 0) (margin : BytesAt s p m.data)
    (room : 154+96*i+76 ≤ m.data.length) (sep : r.toNat+48 ≤ p.toNat) (ctx l : Ptr) :
    ∃ t, Collect.applyRow ctx (slot p i) r l s = .ok () t ∧
      StoreImage.Updated s t p (Cross.updateSlot m i (settled x)).data ∧ t.stackSp = s.stackSp := by
  have z : value s (r+48) = 0 := by rw [data.debt,flat];rfl
  rw [free z]
  exact copy data margin room sep

end Program.CollectCopy
