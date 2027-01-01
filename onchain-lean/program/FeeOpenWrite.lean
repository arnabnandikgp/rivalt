import FeeOpenRule
import StartWrite

namespace Program.FeeOpenWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FeeOpenRule (created)
open AccountView (keyPtr dataPtr)
open FundChunk (Chunk)
open Governance (asBytes)
variable {s : SvmState} {m y ix : Ptr} {msg : Bytes} {ma : Raw}

theorem record (key : BytesAt s (keyPtr m) (asBytes ma.account.key))
    (before : (keyPtr m).toNat+32 ≤ (dataPtr y).toNat)
    (fresh : BytesAt s (dataPtr y) (List.replicate 59 0))
    (sign : BytesAt s ix msg) (wide : 9 ≤ msg.length)
    (after : (dataPtr y).toNat+59 ≤ ix.toNat) (bump : UInt8) :
    ∃ t, FeeOpen.write m y ix bump s = .ok () t ∧
      Chunk s t (dataPtr y) 59 (created ma msg bump) := by
  have bound := ix.toNat_lt
  have h := StartWrite.beginRecord s (dataPtr y) 0x1e6c9e98d01fc90f bump (by omega)
  obtain ⟨t,copy,c⟩ := MakerInitSpan.field h sign 8 1 wide (by omega)
  obtain ⟨u,save,d⟩ := MakerInitSpan.append c key 32 (width ..) (by decide) (by omega) (.inr before)
  refine ⟨u,?_,StartWrite.vacant (i := 43) (n := 16) fresh d (by decide)⟩
  simp only [FeeOpen.write,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rw [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 1 = 1 by rfl,
    show UInt64.ofNat 8 = 8 by rfl] at copy
  rw [copy]
  exact save

end Program.FeeOpenWrite
