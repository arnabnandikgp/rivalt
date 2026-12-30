import BankWirePair
import BankObservationReader

namespace Program.BankObservationSource
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObservation
open BankObservationReader

def Matches (lookup : Derive) (m f : Raw) (t : SvmState) (mp feed : Ptr) :=
  lookup (ObserveFeed.seeds m f) = ObserveFeed.result (ObserveFeed.buf t) (ObserveFeed.search t mp feed)

variable (h : Common s p xs len e)
include h

theorem place : ObserveTime.Place (ptr s) := by
  have low := h.table.below
  have room := h.room
  have align := h.aligned
  have top := BankRefreshPost.clock (s := s) (by omega)
  have lim := s.stackSp.toNat_lt
  exact ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,by omega,by omega,by omega⟩

theorem source (frame : Frame s t used) (below : 40 ≤ used) (above : used ≤ 504)
    (afterRisk : 3 < i) (idx : i < xs.length) (width : (descriptor xs i).dataLen.toNat = 102)
    (matchKey : Matches lookup (row s p xs 1) (row s p xs i) t (GovernRoute.data p xs 1) (accPtr p xs i)) :
    ObserveRefresh.Linked t (GovernRoute.data p xs 1) (GovernRoute.data p xs 2) (GovernRoute.data p xs 3)
      (accPtr p xs i) (ptr s) e lookup (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs i) := by
  have room := h.room
  have dep := frame.level
  have pos := BankRefreshPost.clock (s := s) (by omega)
  have lo := h.table.below
  have quiet := frame.trace
  simp only [traceOf,Prod.mk.injEq] at quiet
  exact ⟨⟨feed h frame idx width,matchKey,fun _ => BankFeedFrame.returned (by omega)⟩,
    (account h frame h.state).bytes,(account h frame h.risk).bytes,BankTable.size.trans h.state.width,
    BankTable.size.trans h.risk.width,layout h afterRisk idx,by omega,
    by rw [pos];exact Nat.le_trans lo (slot h.table h.market.index).high,
    by rw [pos];exact Nat.le_trans lo (slot h.table h.state.index).high,
    place h,by omega,by rw [quiet.2.1,h.slot],by rw [quiet.1,h.time]⟩

theorem funding (frame : Frame s t 416) (record : Data xs 4 283)
    (matchKey : Derives e (row s p xs 4) [Creation.seed "fund",field (row s p xs 1) 42 4]
      (ObserveFundRead.fundResult t (accPtr p xs 1) (accPtr p xs 4) (OwnerPair.program p xs len))) :
    ObserveFundRead.View t (accPtr p xs 1) (accPtr p xs 4) (OwnerPair.program p xs len)
      e (row s p xs 1) (row s p xs 4) :=
  ⟨account h frame record,pid h frame,address h frame h.market.index,BankTable.size.trans record.width,
    by have := h.room;have := frame.level;omega,matchKey⟩

theorem instruction {tag : Bytes} (eq : (message s p xs len).take 8 = tag) :
    BytesAt s (OwnerPair.message p xs) tag := by
  rw [← eq]
  exact BankWirePair.take (BankLayout.instruction h.table.wire h.table.below).2.1 _

end Program.BankObservationSource
