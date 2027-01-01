import PlacementAliasRequest

namespace Program.PlacementAliasPricing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

open PlacementChosen (cursor)
open PlacementBankWitness (index)
open PlacementTickPass (position)
open PlacementPositionRule (address)
open PlacementPositionRoute (start request page)
open PlacementPackedDecision (scratch)
open PlacementBranchStart (buffer)
open PlacementBankOrder (branch)
open PlacementContext (base state)
open BankTable (descriptor record)
open CollectTable (input)
variable {ip : Raw} {b : UInt8} {ctx : Ptr} {a y : SvmState} {m n : Nat}

open PlacementAliasSlot (Passive Selected)
open PlacementContext (Pointers)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementRequestRoute (prepare check post)
variable {rt : StartRule.Runtime} {prior : Ptr}

open PlacementAliasPage (Window Enter)
open PlacementMemberKeep (Local)
variable {r dst acc : Ptr} {raw : Raw}

open PlacementAliasWindow (localStep advance pick)
variable {pagePtr cell : Ptr}

open PlacementRequestImage (Reads Entry)
open PlacementRequestRoute (Terms)
variable {slot now : Ptr}

open PlacementWireImage (Bank)
open PlacementAliasReads (entry reads)

open PlacementAliasRequest (Pricing)
open PlacementPostingRoute (assess route settle)
open CollectSequence (refused)
variable {total : Ptr}

theorem bounds (sel : Selected s p xs i ip) :
    0x400000000 ≤ (position p xs i+53).toNat ∧ (position p xs i+53).toNat+96 < 2^64 := by
  have fit : (position p xs i).toNat + ip.data.length ≤ 2^64 := sel.im.bytes.fits
  have lo : 0x400000000 ≤ (position p xs i).toNat := sel.im.above
  have size := sel.width
  have eq : (position p xs i+53).toNat = (position p xs i).toNat+53 :=
    u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  omega

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (sel : Selected s p xs i ip) (fr : Frame s v used)
include h sel fr

theorem parts (mask ctx prior : Ptr) :
    post s p len xs mask i ctx prior v =
      if word ip 149 = 0 then route s p len xs i ctx prior ip v else .err 6099 v := by
  have im := (PlacementAliasSlot.image h.bank sel fr).bytes
  have size : ip.data.length = 157 := sel.width
  have read (j : Nat) (hj : j+8 ≤ ip.data.length) :
      loadU64 (position p xs i) (UInt64.ofNat j) v = .ok (word ip j) v := by
    rw [RouteRule.wordLoad,position,OwnerRead.wordAt im j hj]
  obtain ⟨lo,hi⟩ := bounds sel
  have slot := inputAddr_ok (room:=96) lo hi v
  have dust : loadU64 (position p xs i) 149 v = .ok (word ip 149) v := read 149 (by omega)
  have cash : loadU64 (position p xs i) 45 v = .ok (word ip 45) v := read 45 (by omega)
  have total : loadU64 (position p xs i) 137 v = .ok (word ip 137) v := read 137 (by omega)
  simp only [post,PlacementFlat.post,ite_true,CreateInvoke.pureBind,
    position] at slot dust cash total ⊢
  rw [bind slot,bind dust]
  by_cases zero : word ip 149 = 0
  · rw [ite_eq_left zero,bind (show SolanaM.require (word ip 149 == 0) 6099 v = .ok () v by
      rw [zero];rfl),bind cash,bind total]
    rfl
  · rw [ite_eq_right zero,refused (show SolanaM.require (word ip 149 == 0) 6099 v = .err 6099 v by
      simp [SolanaM.require,zero,SolanaM.fail])]


theorem bank (ready : Ready s p xs len height e true) (space : 192 ≤ v.stackSp.toNat)
    (ok : Pricing (BankWire.message s p xs len) (rows s p xs).risk ip) :
    Bank v (position p xs i+53) (dataPtr (slots p xs len).risk) (OwnerPair.message p xs)
      (ip.data.drop 53) (BankWire.message s p xs len) (rows s p xs).risk := by
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have pos := PlacementAliasSlot.image h.bank sel fr
  have size := sel.width
  have src := (ReleaseSlot.source pos.bytes pos.above size).1
  rw [Nat.mul_zero,Nat.add_zero,ReleaseSlot.tail] at src
  obtain ⟨hi,image,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  have risk := after im.risk fr
  have lev := fr.level
  exact ⟨space,src.image,by rw [List.length_drop,size];decide,src.above,
    OwnerScratch.keepInput image hi (below fr),ok.size,by omega,
    risk.bytes,im.riskSize,ok.valid,risk.above,ok.market⟩

end Program.PlacementAliasPricing
