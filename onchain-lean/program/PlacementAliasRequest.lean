import PlacementAliasReads

namespace Program.PlacementAliasRequest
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

/-- These are exactly the request facts needed for the pricing frame. -/
structure Pricing (msg : Bytes) (risk ip : Raw) : Prop where
  size : 152 ≤ msg.length
  valid : ActivateBounds.Valid risk
  market : Wire.read msg 63 4 = Wire.read (ip.data.drop 53) 0 4

theorem pricing (ok : Terms s p len xs ip rt slot now prior) :
    Pricing (BankWire.message s p xs len) (rows s p xs).risk ip := by
  let msg := BankWire.message s p xs len
  let book := rows s p xs
  refine ⟨PlaceShape.fits ok.1,ok.2.2.2.2.2.2.2.1.1.2.2.2.2.2.2.2.2.2,?_⟩
  have a : Wire.read (msg.drop 28) 35 4 = Wire.read book.market.data 42 4 :=
    ok.2.2.2.2.2.2.2.2.1.1.2.2.2.2
  have d : Wire.read ip.data 53 4 = Wire.read book.market.data 42 4 :=
    ok.2.2.2.2.2.2.2.1.2.1.2.2.2.2.1
  have eq := a.trans d.symm
  rw [Wire.read,Wire.read,List.drop_drop] at eq
  rw [Wire.read,Wire.read,List.drop_zero]
  exact eq

theorem accepted (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
    (rt : StartRule.Runtime) (facts : Enter s t u p len xs ctx i ip b)
    (room : 1888 ≤ s.stackSp.toNat)
    (op : request s (stamp t) p len (ptr t) xs mask i ctx b u = .ok () z) :
    Pricing (BankWire.message s p xs len) (rows s p xs).risk ip ∧
    ∃ v n prior, n ≤ 1888 ∧ Window s v p len xs ctx n ∧
      post s p len xs mask i ctx prior v = .ok () z := by
  obtain ⟨m,bound,win⟩ := facts.window
  have level := win.frame.level
  obtain ⟨observed,images⟩ := entry h ready rt facts
  have checked (v : SvmState) (prior : Ptr) :
      check t p len xs i ctx (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) b u = .ok prior v →
      Pricing (BankWire.message s p xs len) (rows s p xs).risk ip ∧
      prepare p len xs i ctx u = .ok () v := by
    have spec : check t p len xs i ctx (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) b u = .ok prior v ↔
        Terms s p len xs ip observed (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) prior ∧
        prepare p len xs i ctx u = .ok () v := by
      unfold PlacementRequestRoute.check Terms
      apply PlacementRequestCheck.check images
      intro w run
      obtain ⟨_,_,afterPrep⟩ := PlacementAliasPrepare.prepared h ready pass facts.selected win (by omega) run
      obtain ⟨im,route,page,pos⟩ := reads h ready facts.selected afterPrep.frame
      exact ⟨im,route,page.bytes,pos.bytes⟩
    exact fun run => ⟨pricing (spec.mp run).1,(spec.mp run).2⟩
  rw [PlacementRequestRoute.parts,bind_ok_iff] at op
  obtain ⟨prior,v,call,finish⟩ := op
  obtain ⟨price,run⟩ := checked v prior call
  obtain ⟨n,limit,later⟩ := PlacementAliasPrepare.prepared h ready pass facts.selected win (by omega) run
  exact ⟨price,v,n,prior,by omega,later,finish⟩

end Program.PlacementAliasRequest
