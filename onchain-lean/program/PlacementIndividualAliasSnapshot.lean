import PlacementIndividualAliasLocate
import CollectConnect

namespace Program.PlacementIndividualAliasSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasSearch (derive start)
open CollectView (Effect)
open CollectLookup (mark)
open PlacementIndividualAliasWindow (Window effect advance lookup)
open CollectSelected (Found)
variable {f : Found} {domain : Ptr}

open AccountView (dataPtr)

theorem inspected (pass : CollectSelected.inspect ctx slot f t = .ok a u) :
    a = dataPtr f.risk ∧ u = t := by
  have ro := LaneCashProbe.inspectRisk ctx slot f t
  rw [pass] at ro
  refine ⟨?_,ro⟩
  simp only [CollectSelected.inspect,bind_ok_iff,pure_ok_iff] at pass
  grind

theorem bytes {raw : Bytes} (im : BytesAt t a raw) (width : raw.length = 243)
    (rate : CollectRates.check a t = .ok () t) :
    ∃ risk : Raw, BytesAt t a risk.data ∧ risk.data.length = 243 ∧ ActivateBounds.Valid risk := by
  let risk : Raw := ⟨⟨0,0,false⟩,false,false,raw⟩
  exact ⟨risk,im,width,((CollectRates.checked (a:=risk) im width t).mp rate).1⟩

theorem data (lo : 0x400000000 ≤ acc.toNat) (hi : acc.toNat+331 < 2^64)
    (rate : CollectRates.check (dataPtr acc) t = .ok () t) :
    0x400000000 ≤ (dataPtr acc).toNat ∧
      ∃ risk : Raw, BytesAt t (dataPtr acc) risk.data ∧ risk.data.length = 243 ∧
        ActivateBounds.Valid risk := by
  have ptr : (dataPtr acc).toNat = acc.toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  exact ⟨by omega,bytes (BankWire.image (i:=243) (by omega)) (BankWire.length ..) rate⟩

theorem snapshot (h : Window s t p xs len ctx m) (room : 192 ≤ t.stackSp.toNat)
    (op : Collect.snapshot ctx slot t = .ok a u) :
    Effect t u ctx 192 ∧ Original xs (u.readU64 (ctx+32)) ∧
    0x400000000 ≤ a.toNat ∧
      ∃ risk : Raw, BytesAt u a risk.data ∧ risk.data.length = 243 ∧ ActivateBounds.Valid risk := by
  obtain ⟨resolved,rate⟩ := (CollectConnect.snapshot ..).mp op
  rw [CollectSelected.split,bind_ok_iff] at resolved
  obtain ⟨f,v,found,pass⟩ := resolved
  obtain ⟨rfl,rfl⟩ := inspected pass
  obtain ⟨fr,bits,lo,hi⟩ := PlacementIndividualAliasLocate.locate h room found
  exact ⟨fr,bits,data lo hi rate⟩

end Program.PlacementIndividualAliasSnapshot
