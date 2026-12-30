import BankGrantMap

namespace Program.BankGrantRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateGrant (payer cfg domainPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankGrantStart BankGrantMap BankSetupLedger
open OwnerClock

theorem chunks {msg : Ptr} {r : UInt8} {k : Key} {x : UInt64}
    (data : BytesAt w (msg+8) ([r] ++ asBytes k ++ encode 8 x.toNat)) :
    BytesAt w (msg+8) [r] ∧ BytesAt w (msg+9) (asBytes k) ∧
    BytesAt w (msg+41) (encode 8 x.toNat) := by
  have size : (asBytes k).length = 32 := by simp [asBytes,Wire.width]
  have a := FundChunk.part data 0 1 (by simp [size,Wire.width])
  have b := FundChunk.part data 1 32 (by simp [size,Wire.width])
  have c := FundChunk.part data 33 8 (by simp [size,Wire.width])
  have cut : (asBytes k ++ encode 8 x.toNat).take 32 = asBytes k := by
    rw [← size,List.take_left]
  have late : (asBytes k ++ encode 8 x.toNat).drop 32 = encode 8 x.toNat := by
    rw [← size,List.drop_left]
  simp only [UInt64.add_assoc] at a b c
  change BytesAt w (msg+9) ((asBytes k ++ encode 8 x.toNat).take 32) at b
  change BytesAt w (msg+41) (((asBytes k ++ encode 8 x.toNat).drop 32).take 8) at c
  rw [cut] at b
  rw [late,List.take_of_length_le (by simp [Wire.width])] at c
  exact ⟨a,b,c⟩

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem readback (auth : Auth s t u p xs len) (op : opened t u w p xs len b) :
    let bs := args s p xs len
    CreateGrantEntry.Readback w (payer p xs) (domainPtr p xs) (marketPtr p xs)
      (dst p xs) (OwnerPair.message p xs) (row s p xs 2).account.key (row s p xs 3)
      (role bs) (holder bs) (expiry bs) e.clock.time := by
  have cnt : xs.length = 6 := sh.fits.1
  have tab := table h sh
  have idx : 4 < xs.length := by omega
  have f := frame h sh auth
  have rt := h.frame sh t u b w auth op
  have call := rt.call
  let bs := args s p xs len
  have data : BytesAt s (OwnerPair.message p xs)
      (CreateGrant.selector ++ ([role bs] ++ asBytes (holder bs) ++ encode 8 (expiry bs).toNat)) := by
    have d := BankCreateTerms.payload h.bank.wire h.bank.selector sh.fits
    change BytesAt s _ (CreateGrant.ix (role bs) (holder bs) (expiry bs)) at d
    simp only [CreateGrant.ix,List.append_assoc] at d ⊢
    exact d
  obtain ⟨r,k,x⟩ := chunks (bodyBytes tab idx f call (by decide) rfl
    (by simp [asBytes,Wire.width]) data)
  have bytes := BankSetupRegion.accountData tab f call idx (by decide : 3 < 4)
  have sz : (row s p xs 3).data.length = 83 := BankTable.size.trans sh.market.width
  have dom := BankSetupRegion.accountKey tab f call idx (by decide : 0 < 2) (by decide)
  have below := BankSetupRegion.belowInput f call
  have msg := BankLayout.instruction tab.wire tab.below
  have bound := msg.2.1.fits
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  have wide : 49 ≤ len.toNat := sh.fits.2
  have add : (OwnerPair.message p xs+9).toNat = (OwnerPair.message p xs).toNat+9 :=
    u64_add_ofNat_toNat_noWrap (k := 9) (by omega)
  have fit := bytes.fits
  unfold GovernRoute.data at fit
  have offset : (AccountView.dataPtr (marketPtr p xs)+42).toNat =
      (AccountView.dataPtr (marketPtr p xs)).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by unfold marketPtr;omega)
  have low := tab.below
  have sp := call.stack
  have level := f.level
  have above : s.stackSp.toNat ≤ (AccountView.dataPtr (marketPtr p xs)).toNat :=
    Nat.le_trans low (slot tab (i := 3) (by omega)).high
  refine ⟨⟨r,k,x,by have := msg.1;omega,rt.room,by omega,rt.aligned,rt.time⟩,
    dom.bytes,(RegisterWrite.slice bytes 42 4 (by omega) (by decide)).1,dom.above,by omega,
    Nat.le_trans below (Nat.le_trans low (slot tab idx).high),
    Nat.le_trans below (pay tab (by omega)),Nat.le_trans below (pay tab idx),
    Or.inr (BankSetupSpace.key tab (by decide) idx),Or.inl ?_,Or.inr ?_⟩
  · exact Nat.le_trans (BankSetupSpace.message tab idx (by decide : 88 ≤ 10240)) (by omega)
  · rw [offset]
    exact BankSetupSpace.separate tab (by decide : 3 < 4) idx (n := 46) (by decide)

end Program.BankGrantRead
