import CancelGateInput
import PlacementRawFinancial

namespace Program.CancelGateShape
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open BankObserved
open CancelGateInput (slots rows headers run)

structure Shape (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  actor : (descriptor xs 0).isDup = false
  dom : Field xs 1 82 id
  market : Field xs 2 83 id
  layout : Field xs 3 64 id
  ma : Field xs 4 1698 id
  exec : Field xs 5 124 id
  order : (descriptor xs 6).isDup = false

theorem original {id : Pubkey} (sh : Shape xs id) (i : Nat) (hi : i < 7) :
    (descriptor xs i).isDup = false := by
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.actor
  · exact sh.dom.original
  · exact sh.market.original
  · exact sh.layout.original
  · exact sh.ma.original
  · exact sh.exec.original
  · exact sh.order

theorem listing {d m pid : Ptr} (room : 88 ≤ s.stackSp.toNat)
    (ok : CancelGate.listing d m pid s = .ok () t) :
    Checked s m pid 83 ∧ Frame s t 88 := by
  rw [CancelGate.listing,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,last⟩ := ok
  change (Govern.record m pid 83 0x9ac6e30037d5bedb >>= fun _ => GovernLookup.marketKey m pid) s = _ at first
  rw [bind_ok_iff,OwnerContext.one] at first
  obtain ⟨_,cfg,look⟩ := first
  obtain ⟨mc,rfl⟩ := BankObserved.header cfg
  rw [requireKeyEq_ok_iff] at last
  rw [last.2]
  exact ⟨mc,BankLookup.market room look⟩

/-- Extract all fixed-slot widths and original markers from a successful
header execution, before requesting any agreement on PDA outcomes. -/
theorem required (h : BankObserved.Input s p xs len) (space : 464 ≤ s.stackSp.toNat)
    (many : 7 ≤ xs.length) (ok : headers p len xs s = .ok () t) :
    Shape xs (receiver s p xs len) ∧ Frame s t 464 := by
  rw [headers,CancelGateBank.parts] at ok
  simp only [CancelGateBank.funded,CancelGateBank.mapped,CancelGateBank.listed,CancelGateBank.domain,
    CancelGateBank.start,CancelGateBank.finish,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff] at ok
  obtain ⟨z,⟨c,⟨b,⟨a,⟨v,⟨w,⟨actor,eq⟩,_,done⟩,domain⟩,market⟩,layout⟩,financial⟩,
    x,⟨mark,same⟩,_,endAt⟩ := ok
  subst w v x t
  obtain ⟨dc,f⟩ := BankObservationInputs.domain (by omega) domain
  obtain ⟨mc,g⟩ := listing (by have := f.level;omega) market
  have listed : Frame s b 176 := compose f g
  obtain ⟨lc,k⟩ := PlacementRawMarket.layout (by have := listed.level;omega) layout
  have map : Frame s c 272 := compose listed k
  have addr (checked : Checked c (accPtr p xs 4) (OwnerPair.program p xs len) 1698) :
      ∃ key, Address.Stored c (keyPtr (accPtr p xs 4)) key := by
    have bound : 4 < xs.length := by omega
    have fld := BankDescriptor.passed h bound map checked
    have sl := (BankSlot.setup h.wire h.low (member bound) fld.original).1
    exact ⟨_,keyAfter sl.info.address map⟩
  obtain ⟨ma,⟨_,u,ec⟩,step⟩ := PlacementRawFinancial.financial (by have := map.level;omega) addr financial
  have result : Frame s z 464 := compose map step
  exact ⟨⟨BankDescriptor.original h (i:=0) (by omega) (initial s) actor,
    BankDescriptor.passed h (i:=1) (by omega) (initial s) dc,
    BankDescriptor.passed h (i:=2) (by omega) f mc,
    BankDescriptor.passed h (i:=3) (by omega) listed lc,
    BankDescriptor.passed h (i:=4) (by omega) map ma,
    BankDescriptor.passed h (i:=5) (by omega) (compose map u) ec,
    BankDescriptor.original h (i:=6) (by omega) result mark⟩,result⟩

end Program.CancelGateShape
