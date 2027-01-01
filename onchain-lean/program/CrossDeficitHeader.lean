import AdlPermitHeader
import CrossDeficitWire

namespace Program.CrossDeficitHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  d : Slot s q.domain b.d.raw b.d.funds
  ma : Slot s q.margin b.ma.raw b.ma.funds
  sess : Slot s q.session b.s.raw b.s.funds

def sessionBounds (p : Ptr) : SolanaM Unit := do
  let m := (← loadU32 (dataPtr p) 99).toUInt64
  Owner.check ((← loadU8 (dataPtr p) 98) <= 1 && 103 + m*4 <= (← AccountView.dataLen p))

theorem marginLength (h : Slot s p b.ma.raw b.ma.funds) (width : 162 ≤ b.ma.raw.data.length) :
    AdlPermitHeader.vector p s = .ok () t ↔
    162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧ t = s := by
  have lt : b.ma.raw.data.length < 2^64 := by
    have := h.data.fits
    have := h.high
    have : 0 < ACC_MEM_LO.toNat := by decide
    omega
  have size := OwnerAdmission.readLength h.info (UInt64.ofNat b.ma.raw.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt])
  have read : (s.readU32 (dataPtr p+150)).toNat = Wire.read b.ma.raw.data 150 4 :=
    read32 h.data 150 (by omega)
  have small := (s.readU32 (dataPtr p+150)).toNat_lt
  rw [AdlPermitHeader.vector,bind (RouteRule.intLoad ..)]
  simp only [AccountView.dataLen,rawLoadU64,Bind.bind,SolanaM.bind,Owner.check,size,require_ok_iff,
    decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,UInt32.toNat_toUInt64,
    UInt64.toNat_ofNat',show (162:Ptr).toNat = 162 by rfl,show (96:Ptr).toNat = 96 by rfl,
    Nat.mod_eq_of_lt lt,Nat.mod_eq_of_lt (by omega :
      Wire.read b.ma.raw.data 150 4 * 96 < 2^64),
    Nat.mod_eq_of_lt (by omega : 162 + Wire.read b.ma.raw.data 150 4 * 96 < 2^64),read]

theorem sessionLength (h : Slot s p b.s.raw b.s.funds) (width : 103 ≤ b.s.raw.data.length) :
    sessionBounds p s = .ok () t ↔
    byte b.s.raw 98 ≤ 1 ∧ 103 + Wire.read b.s.raw.data 99 4 * 4 ≤ b.s.raw.data.length ∧ t = s := by
  have lt : b.s.raw.data.length < 2^64 := by
    have := h.data.fits
    have := h.high
    have : 0 < ACC_MEM_LO.toNat := by decide
    omega
  have size := OwnerAdmission.readLength h.info (UInt64.ofNat b.s.raw.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt])
  have read : (s.readU32 (dataPtr p+99)).toNat = Wire.read b.s.raw.data 99 4 :=
    read32 h.data 99 (by omega)
  have small := (s.readU32 (dataPtr p+99)).toNat_lt
  have flag : s.readU8 (dataPtr p+98) = byte b.s.raw 98 := AccountImage.asByte h.data 98 (by omega)
  rw [sessionBounds,bind (RouteRule.intLoad ..),bind (RouteRule.byteLoad ..),flag]
  simp only [AccountView.dataLen,rawLoadU64,Bind.bind,SolanaM.bind,Owner.check,size,require_ok_iff,
    Bool.and_eq_true,and_assoc,decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,UInt32.toNat_toUInt64,
    UInt64.toNat_ofNat',show (103:Ptr).toNat = 103 by rfl,show (4:Ptr).toNat = 4 by rfl,
    Nat.mod_eq_of_lt lt,Nat.mod_eq_of_lt (by omega :
      Wire.read b.s.raw.data 99 4 * 4 < 2^64),
    Nat.mod_eq_of_lt (by omega : 103 + Wire.read b.s.raw.data 99 4 * 4 < 2^64),read]


def inspect (q : Slots) : SolanaM Unit := do
  requireNonDup q.margin 2040
  requireNonDup q.session 2040
  MarketReserves.record q.domain q.pid 82 0x1b7329923fe7bfa7
  MarketReserves.record q.margin q.pid 162 0x30a1c450c38e1198
  AdlPermitHeader.vector q.margin
  MarketReserves.record q.session q.pid 103 0x6fbce88b6dae3640
  sessionBounds q.session
  requireWritable q.margin 2000
  requireWritable q.session 2000

theorem parts (q : Slots) :
    CrossDeficitAccounts.headers q.domain q.margin q.session q.pid = inspect q := by
  simp only [CrossDeficitAccounts.headers,inspect,AdlPermitHeader.vector,sessionBounds,GovernRole.assoc]

theorem accepted (im : Images s q rt b) :
    CrossDeficitAccounts.headers q.domain q.margin q.session q.pid s = .ok () t ↔
      header rt b ∧ t = s := by
  have dRow := MarketReservesHeader.record (r:=b.d) (n:=82) (tag:=0x1b7329923fe7bfa7)
    (view im.low im.d) im.d.balance im.program (by decide)
  have maRow := MarketReservesHeader.record (r:=b.ma) (n:=162) (tag:=0x30a1c450c38e1198)
    (view im.low im.ma) im.ma.balance im.program (by decide)
  have sRow := MarketReservesHeader.record (r:=b.s) (n:=103) (tag:=0x6fbce88b6dae3640)
    (view im.low im.sess) im.sess.balance im.program (by decide)
  rw [parts]
  simp only [inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,od,_,oma,_,vec,_,os,_,sv,_,⟨w,rfl⟩,ws,rfl⟩
    obtain ⟨d,rfl⟩ := (dRow _).mp od
    obtain ⟨ma,rfl⟩ := (maRow _).mp oma
    obtain ⟨cap,rfl⟩ := (marginLength im.ma ma.2.2.1).mp vec
    obtain ⟨sess,rfl⟩ := (sRow _).mp os
    obtain ⟨flag,limit,rfl⟩ := (sessionLength im.sess sess.2.2.1).mp sv
    rw [Nat.mul_comm] at cap limit
    exact ⟨⟨d,ma,cap,sess,flag,limit,im.ma.writable.mp w,im.sess.writable.mp ws⟩,rfl⟩
  · rintro ⟨⟨d,ma,cap,sess,flag,limit,w,ws⟩,eq⟩
    subst t
    rw [Nat.mul_comm] at cap limit
    exact ⟨s,⟨im.ma.info.marker,rfl⟩,s,⟨im.sess.info.marker,rfl⟩,
      s,(dRow _).mpr ⟨d,rfl⟩,s,(maRow _).mpr ⟨ma,rfl⟩,
      s,(marginLength im.ma ma.2.2.1).mpr ⟨cap,rfl⟩,s,(sRow _).mpr ⟨sess,rfl⟩,
      s,(sessionLength im.sess sess.2.2.1).mpr ⟨flag,limit,rfl⟩,
      s,⟨im.ma.writable.mpr w,rfl⟩,im.sess.writable.mpr ws,rfl⟩

end Program.CrossDeficitHeader
