import ReceiptMaterialInput
import ReceiptFinalHeader

namespace Program.ReceiptMaterialHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialInput (Images identify)
open AdlPermitHeader (view vector)
open CollectSequence (bind)
variable (im : Images s q rt b)
include im

theorem checked :
    ReceiptMaterialAccounts.headers q.d q.m q.ma q.ip q.ex q.l q.pid s = .ok () t ↔
      heads rt b ∧ t = s := by
  have dRow := MarketReservesHeader.record (r:=b.d) (n:=82) (tag:=0x1b7329923fe7bfa7)
    (view im.low im.d) im.d.balance im.program (by decide)
  have mRow := MarketReservesHeader.record (r:=b.m) (n:=83) (tag:=0x9ac6e30037d5bedb)
    (view im.low im.m) im.m.balance im.program (by decide)
  have maRow := MarketReservesHeader.record (r:=b.ma) (n:=162) (tag:=0x30a1c450c38e1198)
    (view im.low im.ma) im.ma.balance im.program (by decide)
  have ipRow := MarketReservesHeader.record (r:=b.ip) (n:=157) (tag:=0x3e53b672c047a967)
    (view im.low im.ip) im.ip.balance im.program (by decide)
  have exRow := MarketReservesHeader.record (r:=b.ex) (n:=124) (tag:=0xa82d6fe0ceb6c985)
    (view im.low im.ex) im.ex.balance im.program (by decide)
  have lRow := MarketReservesHeader.record (r:=b.l) (n:=76) (tag:=0x9b8205a5585c3a7f)
    (view im.low im.l) im.l.balance im.program (by decide)
  change (do
    MarketReserves.record q.d q.pid 82 0x1b7329923fe7bfa7
    MarketReserves.record q.m q.pid 83 0x9ac6e30037d5bedb
    MarketReserves.record q.ma q.pid 162 0x30a1c450c38e1198
    vector q.ma
    requireWritable q.ma 2000
    MarketReserves.record q.ip q.pid 157 0x3e53b672c047a967
    requireWritable q.ip 2000
    MarketReserves.record q.ex q.pid 124 0xa82d6fe0ceb6c985
    requireWritable q.ex 2000
    MarketReserves.record q.l q.pid 76 0x9b8205a5585c3a7f
    requireWritable q.l 2000 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,od,_,om,_,oma,_,vec,_,⟨wa,rfl⟩,_,oip,_,⟨wp,rfl⟩,_,oex,_,⟨we,rfl⟩,_,ol,wl,rfl⟩
    obtain ⟨d,rfl⟩ := (dRow _).mp od
    obtain ⟨m,rfl⟩ := (mRow _).mp om
    obtain ⟨ma,rfl⟩ := (maRow _).mp oma
    obtain ⟨size,rfl⟩ := (AdlPermitHeader.count (b:=b.adl) im.ma ma.2.2.1).mp vec
    obtain ⟨ip,rfl⟩ := (ipRow _).mp oip
    obtain ⟨ex,rfl⟩ := (exRow _).mp oex
    obtain ⟨l,rfl⟩ := (lRow _).mp ol
    exact ⟨⟨d,m,ma,size,im.ma.writable.mp wa,ip,im.ip.writable.mp wp,ex,im.ex.writable.mp we,
      l,im.l.writable.mp wl⟩,rfl⟩
  · rintro ⟨⟨d,m,ma,size,wa,ip,wp,ex,we,l,wl⟩,rfl⟩
    exact ⟨_,(dRow _).mpr ⟨d,rfl⟩,_,(mRow _).mpr ⟨m,rfl⟩,
      _,(maRow _).mpr ⟨ma,rfl⟩,_,(AdlPermitHeader.count (b:=b.adl) im.ma ma.2.2.1).mpr ⟨size,rfl⟩,
      _,⟨im.ma.writable.mpr wa,rfl⟩,_,(ipRow _).mpr ⟨ip,rfl⟩,_,⟨im.ip.writable.mpr wp,rfl⟩,
      _,(exRow _).mpr ⟨ex,rfl⟩,_,⟨im.ex.writable.mpr we,rfl⟩,
      _,(lRow _).mpr ⟨l,rfl⟩,im.l.writable.mpr wl,rfl⟩

def read (q : Slots) : SolanaM Unit := do
  identify q
  ReceiptMaterialAccounts.headers q.d q.m q.ma q.ip q.ex q.l q.pid
  ReceiptFinalAccounts.historical q.r q.g q.pid

theorem all : read q s = .ok () t ↔ header rt b ∧ t = s := by
  simp only [read,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,id,_,a,c⟩
    obtain rfl := ReceiptMaterialInput.still id
    obtain ⟨p,rfl⟩ := (checked im).mp a
    obtain ⟨r,rfl⟩ := (ReceiptFinalHeader.historical im.cash).mp c
    exact ⟨⟨p,r⟩,rfl⟩
  · rintro ⟨⟨p,r⟩,rfl⟩
    exact ⟨_,ReceiptMaterialInput.complete im,
      _,(checked im).mpr ⟨p,rfl⟩,(ReceiptFinalHeader.historical im.cash).mpr ⟨r,rfl⟩⟩

end Program.ReceiptMaterialHeader
