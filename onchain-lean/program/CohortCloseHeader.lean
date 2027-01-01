import CohortCloseInput

namespace Program.CohortCloseHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open MarketReservesRule (typed)
open CohortCloseMarkers (Images identify)
open AdlPermitHeader (view vector flag)
open CollectSequence (bind)
open MarketReserves (record)
variable (im : Images s q rt b)
include im

theorem markets :
    CohortCloseAccounts.markets q.st q.risk q.ly q.pid s = .ok () t ↔
    typed rt b.st 51 (encode 8 0xc2a4605fd77b7d00) ∧
    typed rt b.risk 243 (encode 8 0x0daa795200b17e82) ∧ byte b.risk.raw 242 ≤ 1 ∧
    typed rt b.ly 64 (encode 8 0xd6f0d82b7c842afb) ∧ t = s := by
  have stRow := MarketReservesHeader.record (r:=b.st) (n:=51) (tag:=0xc2a4605fd77b7d00)
    (view im.low im.st) im.st.balance im.program (by decide)
  have riskRow := MarketReservesHeader.record (r:=b.risk) (n:=243) (tag:=0x0daa795200b17e82)
    (view im.low im.risk) im.risk.balance im.program (by decide)
  have lyRow := MarketReservesHeader.record (r:=b.ly) (n:=64) (tag:=0xd6f0d82b7c842afb)
    (view im.low im.ly) im.ly.balance im.program (by decide)
  have check (width : 243 ≤ b.risk.raw.data.length) (w : SvmState) :
      flag q.risk s = .ok () w ↔ byte b.risk.raw 242 ≤ 1 ∧ w = s := by
    have eq : s.mem (dataPtr q.risk+242) = byte b.risk.raw 242 :=
      AccountImage.asByte im.risk.data 242 (by omega)
    rw [flag,bind (RouteRule.byteLoad ..),Owner.check,require_ok_iff,decide_eq_true_eq]
    change s.mem _ ≤ _ ∧ _ ↔ _
    rw [eq]
  change (do
    record q.st q.pid 51 0xc2a4605fd77b7d00
    record q.risk q.pid 243 0x0daa795200b17e82
    flag q.risk
    record q.ly q.pid 64 0xd6f0d82b7c842afb : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,ost,_,ork,_,test,ol⟩
    obtain ⟨st,rfl⟩ := (stRow _).mp ost
    obtain ⟨risk,rfl⟩ := (riskRow _).mp ork
    obtain ⟨f,rfl⟩ := (check risk.2.2.1 _).mp test
    exact ⟨st,risk,f,(lyRow _).mp ol⟩
  · rintro ⟨st,risk,f,ly,rfl⟩
    exact ⟨_,(stRow _).mpr ⟨st,rfl⟩,_,(riskRow _).mpr ⟨risk,rfl⟩,
      _,(check risk.2.2.1 _).mpr ⟨f,rfl⟩,(lyRow _).mpr ⟨ly,rfl⟩⟩

theorem receiver :
    CohortCloseAccounts.receiver q.ma q.ip q.ex q.c q.pid s = .ok () t ↔
    typed rt b.ma 162 (encode 8 0x30a1c450c38e1198) ∧
    162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧
    typed rt b.ip 157 (encode 8 0x3e53b672c047a967) ∧
    typed rt b.ex 124 (encode 8 0xa82d6fe0ceb6c985) ∧
    typed rt b.c 127 (encode 8 0x12de1c2710f6f5cd) ∧
    b.ma.raw.account.writable = true ∧ b.ip.raw.account.writable = true ∧
    b.ex.raw.account.writable = true ∧ t = s := by
  have maRow := MarketReservesHeader.record (r:=b.ma) (n:=162) (tag:=0x30a1c450c38e1198)
    (view im.low im.ma) im.ma.balance im.program (by decide)
  have ipRow := MarketReservesHeader.record (r:=b.ip) (n:=157) (tag:=0x3e53b672c047a967)
    (view im.low im.ip) im.ip.balance im.program (by decide)
  have exRow := MarketReservesHeader.record (r:=b.ex) (n:=124) (tag:=0xa82d6fe0ceb6c985)
    (view im.low im.ex) im.ex.balance im.program (by decide)
  have cRow := MarketReservesHeader.record (r:=b.c) (n:=127) (tag:=0x12de1c2710f6f5cd)
    (view im.low im.c) im.c.balance im.program (by decide)
  have count (sz : 162 ≤ b.ma.raw.data.length) (w : SvmState) :=
    AdlPermitHeader.count (b:=b.cash.adl) (t:=w) im.ma sz
  change (do
    record q.ma q.pid 162 0x30a1c450c38e1198
    vector q.ma
    record q.ip q.pid 157 0x3e53b672c047a967
    record q.ex q.pid 124 0xa82d6fe0ceb6c985
    record q.c q.pid 127 0x12de1c2710f6f5cd
    requireWritable q.ma 2000
    requireWritable q.ip 2000
    requireWritable q.ex 2000 : SolanaM Unit) s = .ok () t ↔ _
  simp only [bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,a,_,n,_,f,_,g,_,k,_,⟨ma,rfl⟩,_,⟨ip,rfl⟩,ex,rfl⟩
    obtain ⟨m,rfl⟩ := (maRow _).mp a
    obtain ⟨num,rfl⟩ := (count m.2.2.1 _).mp n
    obtain ⟨i,rfl⟩ := (ipRow _).mp f
    obtain ⟨e,rfl⟩ := (exRow _).mp g
    obtain ⟨c,rfl⟩ := (cRow _).mp k
    exact ⟨m,num,i,e,c,im.ma.writable.mp ma,im.ip.writable.mp ip,im.ex.writable.mp ex,rfl⟩
  · rintro ⟨m,num,i,e,c,ma,ip,ex,rfl⟩
    exact ⟨_,(maRow _).mpr ⟨m,rfl⟩,_,(count m.2.2.1 _).mpr ⟨num,rfl⟩,
      _,(ipRow _).mpr ⟨i,rfl⟩,_,(exRow _).mpr ⟨e,rfl⟩,_,(cRow _).mpr ⟨c,rfl⟩,
      _,⟨im.ma.writable.mpr ma,rfl⟩,_,⟨im.ip.writable.mpr ip,rfl⟩,im.ex.writable.mpr ex,rfl⟩

def read (q : Slots) : SolanaM Unit := do
  identify q
  TopUpInsurance.records q.d q.m q.i q.pid
  TopUpInsurance.assets q.mint q.v q.w q.tok
  FlatDefaultAccounts.ledgers q.l q.pool q.j q.pid
  CohortCloseAccounts.markets q.st q.risk q.ly q.pid
  CohortCloseAccounts.receiver q.ma q.ip q.ex q.c q.pid

theorem checked : read q s = .ok () t ↔ header rt b ∧ t = s := by
  simp only [read,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,id,_,a,_,k,_,c,_,d,e⟩
    obtain ⟨payer,rfl⟩ := (CohortCloseMarkers.checked im).mp id
    obtain ⟨p,rfl⟩ := (TopUpInsuranceHeader.records im.flat.parents).mp a
    obtain ⟨assets,rfl⟩ := (TopUpInsuranceHeader.assetsChecked im.flat.tokens).mp k
    obtain ⟨l,rfl⟩ := (FlatDefaultHeader.ledgersChecked im.flat).mp c
    obtain ⟨st,risk,f,ly,rfl⟩ := (markets im).mp d
    obtain ⟨ma,n,ip,ex,cap,w1,w2,w3,rfl⟩ := (receiver im).mp e
    exact ⟨⟨payer,p,assets,l,⟨st,risk,f,w1,w2,w3⟩,ma,n,ip,ly,ex,cap⟩,rfl⟩
  · rintro ⟨⟨pay,p,assets,l,⟨st,risk,f,w1,w2,w3⟩,ma,n,ip,ly,ex,cap⟩,rfl⟩
    exact ⟨_,(CohortCloseMarkers.checked im).mpr ⟨pay,rfl⟩,
      _,(TopUpInsuranceHeader.records im.flat.parents).mpr ⟨p,rfl⟩,
      _,(TopUpInsuranceHeader.assetsChecked im.flat.tokens).mpr ⟨assets,rfl⟩,
      _,(FlatDefaultHeader.ledgersChecked im.flat).mpr ⟨l,rfl⟩,
      _,(markets im).mpr ⟨st,risk,f,ly,rfl⟩,(receiver im).mpr ⟨ma,n,ip,ex,cap,w1,w2,w3,rfl⟩⟩

end Program.CohortCloseHeader
