import FlatDefaultInput

namespace Program.FlatDefaultHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultInput (Images identify)
open AdlPermitHeader (view flag privatePart)
open CollectSequence (bind)
variable (im : Images s q rt b)
include im

theorem riskChecked :
    FlatDefaultAccounts.riskRecords q.st q.risk q.ma q.ip q.r q.pid s = .ok () t ↔
    riskRecords rt b ∧ t = s := by
  have stRow := MarketReservesHeader.record (r:=b.st) (n:=51) (tag:=0xc2a4605fd77b7d00)
    (view im.low im.st) im.st.balance im.program (by decide)
  have riskRow := MarketReservesHeader.record (r:=b.risk) (n:=243) (tag:=0x0daa795200b17e82)
    (view im.low im.risk) im.risk.balance im.program (by decide)
  have check (width : 243 ≤ b.risk.raw.data.length) (w : SvmState) :
      flag q.risk s = .ok () w ↔ byte b.risk.raw 242 ≤ 1 ∧ w = s := by
    have eq : s.mem (dataPtr q.risk+242) = byte b.risk.raw 242 :=
      AccountImage.asByte im.risk.data 242 (by omega)
    rw [flag,bind (RouteRule.byteLoad ..),Owner.check,require_ok_iff,decide_eq_true_eq]
    change s.mem _ ≤ _ ∧ _ ↔ _
    rw [eq]
  change (do
    MarketReserves.record q.st q.pid 51 0xc2a4605fd77b7d00
    MarketReserves.record q.risk q.pid 243 0x0daa795200b17e82
    flag q.risk
    requireWritable q.ma 2000
    requireWritable q.ip 2000
    requireWritable q.r 2000 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,ost,_,ork,_,test,_,⟨ma,rfl⟩,_,⟨ip,rfl⟩,r,rfl⟩
    obtain ⟨st,rfl⟩ := (stRow _).mp ost
    obtain ⟨risk,rfl⟩ := (riskRow _).mp ork
    obtain ⟨f,rfl⟩ := (check risk.2.2.1 _).mp test
    exact ⟨⟨st,risk,f,im.ma.writable.mp ma,im.ip.writable.mp ip,im.r.writable.mp r⟩,rfl⟩
  · rintro ⟨⟨st,risk,f,ma,ip,r⟩,rfl⟩
    exact ⟨_,(stRow _).mpr ⟨st,rfl⟩,_,(riskRow _).mpr ⟨risk,rfl⟩,
      _,(check risk.2.2.1 _).mpr ⟨f,rfl⟩,_,⟨im.ma.writable.mpr ma,rfl⟩,
      _,⟨im.ip.writable.mpr ip,rfl⟩,im.r.writable.mpr r,rfl⟩

theorem ledgersChecked :
    FlatDefaultAccounts.ledgers q.l q.pool q.j q.pid s = .ok () t ↔
    ledgers rt b ∧ t = s := by
  have ledger := MarketReservesHeader.record (r:=b.l) (n:=76) (tag:=0x9b8205a5585c3a7f)
    (view im.low im.l) im.l.balance im.program (by decide)
  have pool := MarketReservesHeader.record (r:=b.pool) (n:=88) (tag:=0x51b763cb3a2c481a)
    (view im.low im.pool) im.pool.balance im.program (by decide)
  have journal := MarketReservesHeader.record (r:=b.j) (n:=204) (tag:=0x94bbb0cb5d3e1bf2)
    (view im.low im.j) im.j.balance im.program (by decide)
  simp only [FlatDefaultAccounts.ledgers,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,one,_,⟨wl,rfl⟩,_,two,_,⟨wp,rfl⟩,_,three,wj,rfl⟩
    obtain ⟨l,rfl⟩ := (ledger _).mp one
    obtain ⟨p,rfl⟩ := (pool _).mp two
    obtain ⟨j,rfl⟩ := (journal _).mp three
    exact ⟨⟨l,im.l.writable.mp wl,p,im.pool.writable.mp wp,j,im.j.writable.mp wj⟩,rfl⟩
  · rintro ⟨⟨l,wl,p,wp,j,wj⟩,rfl⟩
    exact ⟨_,(ledger _).mpr ⟨l,rfl⟩,_,⟨im.l.writable.mpr wl,rfl⟩,
      _,(pool _).mpr ⟨p,rfl⟩,_,⟨im.pool.writable.mpr wp,rfl⟩,
      _,(journal _).mpr ⟨j,rfl⟩,im.j.writable.mpr wj,rfl⟩

def read (q : Slots) : SolanaM Unit := do
  identify q
  TopUpInsurance.records q.d q.m q.i q.pid
  FlatDefaultAccounts.riskRecords q.st q.risk q.ma q.ip q.r q.pid
  AdlPermitAccounts.privateRows q.e q.ma q.ip q.layout q.r q.pid
  TopUpInsurance.assets q.mint q.v q.w q.tok
  FlatDefaultAccounts.ledgers q.l q.pool q.j q.pid

theorem checked : read q s = .ok () t ↔ header rt b ∧ t = s := by
  simp only [read,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,id,_,a,_,k,_,c,_,d,e⟩
    obtain rfl := FlatDefaultInput.still id
    obtain ⟨p,rfl⟩ := (TopUpInsuranceHeader.records im.parents).mp a
    obtain ⟨r,rfl⟩ := (riskChecked im).mp k
    obtain ⟨f,rfl⟩ := (privatePart im.adl).mp c
    obtain ⟨assets,rfl⟩ := (TopUpInsuranceHeader.assetsChecked im.tokens).mp d
    obtain ⟨l,rfl⟩ := (ledgersChecked im).mp e
    exact ⟨⟨p,r,f,assets,l⟩,rfl⟩
  · rintro ⟨⟨p,r,f,assets,l⟩,rfl⟩
    exact ⟨_,FlatDefaultInput.complete im,_,(TopUpInsuranceHeader.records im.parents).mpr ⟨p,rfl⟩,
      _,(riskChecked im).mpr ⟨r,rfl⟩,_,(privatePart im.adl).mpr ⟨f,rfl⟩,
      _,(TopUpInsuranceHeader.assetsChecked im.tokens).mpr ⟨assets,rfl⟩,
      (ledgersChecked im).mpr ⟨l,rfl⟩⟩

end Program.FlatDefaultHeader
