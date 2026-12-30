import BankObservationSource

namespace Program.BankObservationBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObservation
open BankObservationReader
open BankObservationSource

/-! A common start, then one of two address sequences. The funded
instruction consumes one additional record before reading the feed. -/
def Source (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (lookup : Derive) (i : Nat) :=
  Matches lookup (row s p xs 1) (row s p xs i) t (GovernRoute.data p xs 1) (accPtr p xs i)

def Fund (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  Derives e (row s p xs 4) [Creation.seed "fund",field (row s p xs 1) 42 4]
    (ObserveFundRead.fundResult t (accPtr p xs 1) (accPtr p xs 4) (OwnerPair.program p xs len))

structure Plain (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) : Prop where
  shared : Common s p xs len e
  count : xs.length = 5
  wide : 8 ≤ len
  tag : (message s p xs len).take 8 = fiveTag
  size : (descriptor xs 4).dataLen.toNat = 102
  reader : Reader s p xs len e
  service : ∀ t, auth (slots p xs 4 len) 1 (start s) = .ok () t → Source s t p xs lookup 4

structure Funded (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) : Prop where
  shared : Common s p xs len e
  count : xs.length = 6
  wide : 8 ≤ len
  tag : (message s p xs len).take 8 = sixTag
  size : (descriptor xs 5).dataLen.toNat = 102
  data : Data xs 4 283
  reader : Reader s p xs len e
  funding : ∀ t, auth (slots p xs 5 len) 2 (start s) = .ok () t → Fund s t p xs len e
  service : ∀ t u, auth (slots p xs 5 len) 2 (start s) = .ok () t → fund (slots p xs 5 len) t = .ok () u →
    Source s u p xs lookup 5

theorem plain (h : Plain s p xs len e lookup) : BankRefreshPost.Plain s p xs len e lookup := by
  have n := h.count
  refine ⟨valid h.shared,h.wide,n,rfl,instruction h.shared h.tag,BankObservationReader.read h.shared h.reader,?_⟩
  intro t ok
  exact source h.shared (beforeFeed h.shared h.reader 4 1 ok)
    (by decide) (by decide) (by decide) (by omega) h.size (h.service t ok)

theorem funded (h : Funded s p xs len e lookup) : BankRefreshPost.Funded s p xs len e lookup := by
  have n := h.count
  have fundView (t : SvmState) (ok : auth (slots p xs 5 len) 2 (start s) = .ok () t) :=
    funding h.shared (beforeFeed h.shared h.reader 5 2 ok) h.data (h.funding t ok)
  refine ⟨valid h.shared,h.wide,n,rfl,instruction h.shared h.tag,BankObservationReader.read h.shared h.reader,
    fundView,?_,BankTable.next h.shared.table h.shared.risk h.data.index⟩
  intro t u ok cfg
  have frame : Frame s u 504 := compose (beforeFeed h.shared h.reader 5 2 ok)
    ((ObserveFundRead.checked (fundView t ok)).frame u cfg)
  exact source h.shared frame (by decide) (by decide) (by decide) (by omega) h.size (h.service t u ok cfg)

theorem committed (h : Plain s p xs len e lookup ∨ Funded s p xs len e lookup)
    (ok : Observe.entry p s = .ok () t) : BankRefreshPost.Result s t p xs len e lookup := by
  rcases h with h|h
  · exact BankRefreshPost.plain h.shared.table (by have := h.shared.room;omega) ok (plain h)
  · exact BankRefreshPost.funded h.shared.table (by have := h.shared.room;omega) ok (funded h)

end Program.BankObservationBank
