import CohortCloseEmit
import ReceiptMaterialEventPair

namespace Program.CohortCloseEventInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr dataPtr)
open FundBuffer (Source Prefix)
open ReceiptFinalHistorical (atoms amount)
open Governance (field)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant)
variable {s t u : SvmState} {r pool ctx ex p q : Ptr} {a b e : Row} {xs old dest : Bytes}

structure Takeover (s : SvmState) (r pool : Ptr) (a b : Row) : Prop where
  id : Address.Stored s (keyPtr r) a.raw.account.key
  receipt : Source s (dataPtr r) a.raw.data
  settlement : Source s pool b.raw.data
  width : 354 ≤ a.raw.data.length
  poolWidth : 64 ≤ b.raw.data.length

def next (a : Row) (k : Nat) := encode 8 (word a.raw k + 1).toNat
def gross (a : Row) := atoms a 298 * 10^12

def takeover (a b : Row) :=
  encode 8 0x4ab0497a47c05fd6 ++ [7] ++ field a.raw 10 36 ++ address a ++ field a.raw 46 60 ++
  next a 218 ++ field a.raw 106 32 ++ field a.raw 226 16 ++ field a.raw 214 4 ++
  field a.raw 258 24 ++ field a.raw 154 32 ++ field a.raw 338 16 ++ field a.raw 306 32 ++
  field a.raw 298 8 ++ field b.raw 48 16 ++ encode 16 (amount a 258) ++
  encode 16 ((amount a 258 + gross a) % 2^128) ++ encode 16 (gross a)

def present (xs : Bytes) := PlaceShape.bit xs 0 == 1
def size (xs : Bytes) : Nat := if present xs then 75 else 1
def detail (xs : Bytes) := if present xs then xs.take 75 else [0]
def arrival (e : Row) (xs : Bytes) :=
  if present xs then xs.take 19 ++ field e.raw 100 8 ++ (xs.drop 27).take 48 else [0]

structure Contribution (s : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  data : Source s p xs
  room : size xs ≤ xs.length

structure Movement (s : SvmState) (ctx ex : Ptr) (e : Row) (old dest : Bytes) : Prop where
  record : Source s ex e.raw.data
  width : 116 ≤ e.raw.data.length
  prior : Contribution s (ctx+240) old
  current : Contribution s (ctx+328) dest

def movement (e : Row) (old dest : Bytes) :=
  encode 8 0x69ba7d4503072022 ++ [7] ++ field e.raw 42 32 ++ field e.raw 75 6 ++
  field e.raw 10 32 ++ next e 108 ++ detail old ++ arrival e dest

theorem preserve {i n : Nat} {body : Bytes} (h : Prefix n s t p body i) (src : Source s q xs) :
    BytesAt t q xs :=
  OwnerScratch.keepInput src.image src.above (show OwnerScratch.Below s t t.stackSp from
    ⟨rfl,h.frame.keeps⟩)

theorem incr {i n : Nat} {body : Bytes} (h : Prefix n s t p body i)
    (src : Source s q a.raw.data) (k : Nat) (fit : k+8 ≤ a.raw.data.length)
    (space : 16+i+8 ≤ n := by decide) :
    ∃ u, (do storeU64 (p+16) (UInt64.ofNat i) ((← loadU64 q (UInt64.ofNat k))+1)) t =
      .ok () u ∧ Prefix n s u p (body ++ next a k) (i+8) := by
  have read := OwnerRead.wordAt (raw:=a.raw) (preserve h src) k fit
  simp only [bind (RouteRule.wordLoad t q (UInt64.ofNat k)),read]
  exact constant h _ space

end Program.CohortCloseEventInput
