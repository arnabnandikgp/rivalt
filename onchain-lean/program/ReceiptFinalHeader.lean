import ReceiptFinalInput
import FlatDefaultHeader

namespace Program.ReceiptFinalHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalInput (Images identify)
open AdlPermitHeader (view)
open CollectSequence (bind)
variable (im : Images s q rt b)
include im

def flag (p : Ptr) : SolanaM Unit := do
  Owner.check ((← loadU8 (dataPtr p) 94) <= 1)

theorem historical :
    ReceiptFinalAccounts.historical q.r q.g q.pid s = .ok () t ↔
    ReceiptFinalHistorical.records rt b.r b.g ∧ t = s := by
  have rr := MarketReservesHeader.record (r:=b.r) (n:=370) (tag:=0xce0df12a564da44a)
    (view im.low im.r) im.r.balance im.program (by decide)
  have gg := MarketReservesHeader.record (r:=b.g) (n:=103) (tag:=0x261d9ad26fda9fd7)
    (view im.low im.g) im.g.balance im.program (by decide)
  have check (width : 103 ≤ b.g.raw.data.length) (w : SvmState) :
      flag q.g s = .ok () w ↔ byte b.g.raw 94 ≤ 1 ∧ w = s := by
    have eq : s.mem (dataPtr q.g+94) = byte b.g.raw 94 :=
      AccountImage.asByte im.g.data 94 (by omega)
    rw [flag,bind (RouteRule.byteLoad ..),Owner.check,require_ok_iff,decide_eq_true_eq]
    change s.mem _ ≤ _ ∧ _ ↔ _
    rw [eq]
  change (do
    MarketReserves.record q.r q.pid 370 0xce0df12a564da44a
    MarketReserves.record q.g q.pid 103 0x261d9ad26fda9fd7
    flag q.g
    requireWritable q.g 2000 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,or,_,og,_,test,g,rfl⟩
    obtain ⟨r,rfl⟩ := (rr _).mp or
    obtain ⟨m,rfl⟩ := (gg _).mp og
    obtain ⟨f,rfl⟩ := (check m.2.2.1 _).mp test
    exact ⟨⟨r,m,f,im.g.writable.mp g⟩,rfl⟩
  · rintro ⟨⟨r,m,f,g⟩,rfl⟩
    exact ⟨_,(rr _).mpr ⟨r,rfl⟩,_,(gg _).mpr ⟨m,rfl⟩,
      _,(check m.2.2.1 _).mpr ⟨f,rfl⟩,im.g.writable.mpr g,rfl⟩

def read (q : Slots) : SolanaM Unit := do
  identify q
  TopUpInsurance.records q.d q.m q.i q.pid
  TopUpInsurance.assets q.mint q.v q.w q.tok
  FlatDefaultAccounts.ledgers q.l q.pool q.j q.pid
  ReceiptFinalAccounts.historical q.r q.g q.pid

theorem checked : read q s = .ok () t ↔ header rt b ∧ t = s := by
  simp only [read,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,id,_,a,_,d,_,e,f⟩
    obtain rfl := ReceiptFinalInput.still id
    obtain ⟨p,rfl⟩ := (TopUpInsuranceHeader.records im.cash.parents).mp a
    obtain ⟨assets,rfl⟩ := (TopUpInsuranceHeader.assetsChecked im.cash.tokens).mp d
    obtain ⟨l,rfl⟩ := (FlatDefaultHeader.ledgersChecked im.cash).mp e
    obtain ⟨c,rfl⟩ := (historical im).mp f
    exact ⟨⟨p,assets,l,c⟩,rfl⟩
  · rintro ⟨⟨p,assets,l,c⟩,rfl⟩
    exact ⟨_,ReceiptFinalInput.complete im,
      _,(TopUpInsuranceHeader.records im.cash.parents).mpr ⟨p,rfl⟩,
      _,(TopUpInsuranceHeader.assetsChecked im.cash.tokens).mpr ⟨assets,rfl⟩,
      _,(FlatDefaultHeader.ledgersChecked im.cash).mpr ⟨l,rfl⟩,
      (historical im).mpr ⟨c,rfl⟩⟩

end Program.ReceiptFinalHeader
