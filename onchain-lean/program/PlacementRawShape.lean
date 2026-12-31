import PlacementRawFinancial

namespace Program.PlacementRawShape
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput BankObserved
open BankTable (descriptor member Data)
open PlacementRoute (headers)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {i n : Nat}

structure Front (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  actor : (descriptor xs 0).isDup = false
  dom : Field xs 1 82 id
  sig : Field xs 2 76 id
  market : Field xs 3 83 id
  status : Field xs 4 51 id

structure Shape (xs : List SerializedAccSpec) (id : Pubkey) : Prop extends Front xs id where
  risk : Field xs 5 243 id
  layout : Field xs 6 64 id
  ma : Field xs 7 1698 id
  exec : Field xs 8 124 id
  order : (descriptor xs 9).isDup = false

theorem original {id : Pubkey} (sh : Shape xs id) (i : Nat) (hi : i < 10) :
    (descriptor xs i).isDup = false := by
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨
      i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.actor
  · exact sh.dom.original
  · exact sh.sig.original
  · exact sh.market.original
  · exact sh.status.original
  · exact sh.risk.original
  · exact sh.layout.original
  · exact sh.ma.original
  · exact sh.exec.original
  · exact sh.order

variable (h : BankObserved.Input s p xs len) (space : 752 ≤ s.stackSp.toNat)
    (many : 10 ≤ xs.length)
include h space many

theorem first (ok : PlacementBank.listed (PlacementBankInput.slots p xs len) s = .ok () t) :
    Front xs (receiver s p xs len) ∧ Frame s t 352 := by
  simp only [PlacementBank.listed,PlacementBank.signed,PlacementBank.domain,PlacementBank.start,
    bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff] at ok
  obtain ⟨b,⟨a,⟨z,⟨w,⟨mark,eq⟩,_,endAt⟩,domain⟩,sign⟩,market⟩ := ok
  subst z w
  obtain ⟨dc,f⟩ := BankObservationInputs.domain (by omega) domain
  obtain ⟨sc,g⟩ := PlacementRawHeader.signing (by have := f.level;omega) sign
  have two : Frame s b 176 := compose f g
  obtain ⟨mc,⟨_,next,st⟩,last⟩ := PlacementRawMarket.listing (by have := two.level;omega) market
  exact ⟨⟨BankDescriptor.original h (i:=0) (by omega) (initial s) mark,
    BankDescriptor.passed h (i:=1) (by omega) (initial s) dc,
    BankDescriptor.passed h (i:=2) (by omega) f sc,
    BankDescriptor.passed h (i:=3) (by omega) two mc,
    BankDescriptor.passed h (i:=4) (by omega) (compose two next) st⟩,compose two last⟩

theorem required (ok : headers p len xs s = .ok () t) :
    Shape xs (receiver s p xs len) ∧ Frame s t 752 := by
  change PlacementBank.fixed (PlacementBankInput.slots p xs len) s = _ at ok
  rw [PlacementBank.parts] at ok
  simp only [PlacementBank.funded,PlacementBank.mapped,PlacementBank.priced,
    PlacementBank.finish,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireWritable_ok_iff] at ok
  obtain ⟨z,⟨c,⟨b,⟨a,front,risk⟩,layout⟩,financial⟩,v,⟨mark,eq⟩,_,endAt⟩ := ok
  subst v t
  obtain ⟨rows,f⟩ := first h space many front
  obtain ⟨rc,g⟩ := PlacementRawMarket.snapshot (by have := f.level;omega) risk
  have snap : Frame s b 464 := compose f g
  obtain ⟨lc,k⟩ := PlacementRawMarket.layout (by have := snap.level;omega) layout
  have map : Frame s c 560 := compose snap k
  have addr (checked : Checked c (accPtr p xs 7) (OwnerPair.program p xs len) 1698) :
      ∃ key, Address.Stored c (AccountView.keyPtr (accPtr p xs 7)) key := by
    have bound : 7 < xs.length := by omega
    have fld := BankDescriptor.passed h bound map checked
    have sl := (BankSlot.setup h.wire h.low (member bound) fld.original).1
    exact ⟨_,keyAfter sl.info.address map⟩
  obtain ⟨mc,⟨_,u,ec⟩,step⟩ := PlacementRawFinancial.financial (by have := map.level;omega) addr financial
  have done : Frame s z 752 := compose map step
  exact ⟨⟨rows,BankDescriptor.passed h (i:=5) (by omega) f rc,
    BankDescriptor.passed h (i:=6) (by omega) snap lc,
    BankDescriptor.passed h (i:=7) (by omega) map mc,
    BankDescriptor.passed h (i:=8) (by omega) (compose map u) ec,
    BankDescriptor.original h (i:=9) (by omega) done mark⟩,done⟩

end Program.PlacementRawShape
