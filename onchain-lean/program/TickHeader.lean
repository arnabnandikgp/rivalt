import TickSelect

namespace Program.TickHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage Governance Creation
open TickSelect TickLocationImage

/-! The page header binds the selected account to the market, shard,
side and signed page supplied by the recomputed member. -/
def seeds (l : Raw) (shard : Nat) (loc : Venue.Tick.Location) :=
  [seed "tick",field l 42 4,[loc.side],encode 2 shard,Cross.enc 8 loc.page]

def accepts (e : Env) (a l : Raw) (shard : Nat) (loc : Venue.Tick.Location) : Prop :=
  record e a (seeds l shard loc) 4393 [238,177,195,156,207,197,64,131] = true ∧
  a.account.writable = true ∧ field a 10 4 = field l 42 4 ∧ byte a 14 = loc.side ∧
  read a.data 15 2 = shard ∧ RiskWire.signed a.data 17 8 = loc.page ∧ word a 25 = 1

structure View (s : SvmState) (rec member buf pid acc : Ptr) (e : Env)
    (a r l : Raw) (loc : Venue.Tick.Location) : Prop where
  data : GovernInput.Image s acc a
  id : Address.Stored s pid e.runtime.clearing
  recordData : BytesAt s rec r.data
  position : BytesAt s member (locationBytes loc)
  size : a.data.length = 4393
  recSize : r.data.length = 124
  market : field r 75 4 = field l 42 4
  derivation : e.derive (seeds l (read r.data 79 2) loc) =
    some (a.account.key,s.readU8 (buf+120))
  signed : -(2^63) ≤ loc.page ∧ loc.page < 2^63

variable {s t : SvmState} {rec member buf pid acc : Ptr} {e : Env}
    {a r l : Raw} {loc : Venue.Tick.Location}

theorem market (x : BytesAt s acc a.data) (y : BytesAt s rec r.data)
    (size : a.data.length = 4393) (len : r.data.length = 124) :
    s.readU32 (acc+10) = s.readU32 (rec+75) ↔ field a 10 4 = field r 75 4 := by
  have left : (s.readU32 (acc+10)).toNat = read a.data 10 4 := read32 x 10 (by omega)
  have right : (s.readU32 (rec+75)).toNat = read r.data 75 4 := read32 y 75 (by omega)
  rw [← UInt32.toNat_inj,left,right]
  change decode (field a 10 4) = decode (field r 75 4) ↔ _
  have u := (Output.recover (field a 10 4)).2
  have v := (Output.recover (field r 75 4)).2
  rw [show (field a 10 4).length = 4 by simp [field,size]] at u
  rw [show (field r 75 4).length = 4 by simp [field,len]] at v
  exact ⟨fun h => u.symm.trans ((congrArg (encode 4) h).trans v),congrArg decode⟩

theorem signed (x : Ptr) (z : Int) (hz : -(2^63) ≤ z ∧ z < 2^63) :
    x = UInt64.ofNat (z%2^64).toNat ↔ x.toBitVec.toInt = z := by
  rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  have := x.toNat_lt
  by_cases neg : z < 0
  · rw [show z%2^64 = z+2^64 by omega]
    split <;> omega
  · rw [Int.emod_eq_of_lt (by omega) (by omega)]
    split <;> omega

theorem checked (h : View s rec member buf pid acc e a r l loc) (dest : Ptr) :
    header rec member buf pid acc s = .ok dest t ↔
      accepts e a l (read r.data 79 2) loc ∧ dest = AccountView.dataPtr acc ∧ t = s := by
  let p := AccountView.dataPtr acc
  have hd (u : SvmState) := GovernInput.record (e := e) (t := u) h.data h.id 4393
    0x8340c5cf9cc3b1ee h.size (by rw [h.size];decide) 6021
  have wr : (¬s.mem (acc+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true :=
    h.data.writable
  have bump : s.mem (p+9) = byte a 9 := AccountImage.asByte h.data.bytes 9 (by rw [h.size];decide)
  have side : s.mem (p+14) = byte a 14 := AccountImage.asByte h.data.bytes 14 (by rw [h.size];decide)
  have id := (market h.data.bytes h.recordData h.size h.recSize).trans (by rw [h.market])
  have sh : s.readU16 (p+15) = s.readU16 (rec+79) ↔ read a.data 15 2 = read r.data 79 2 := by
    rw [← UInt16.toNat_inj]
    have i : (s.readU16 (p+15)).toNat = read a.data 15 2 :=
      OwnerRead.read16 h.data.bytes 15 (by rw [h.size];decide)
    have j : (s.readU16 (rec+79)).toNat = read r.data 79 2 :=
      OwnerRead.read16 h.recordData 79 (by rw [h.recSize];decide)
    rw [i,j]
  have pg := signed (s.readU64 (p+17)) loc.page h.signed
  have num : (s.readU64 (p+17)).toNat = read a.data 17 8 :=
    read64 h.data.bytes 17 (by rw [h.size];decide)
  rw [OwnerDelegate.signedRead num] at pg
  have v : s.readU64 (p+25) = word a 25 := OwnerRead.wordAt h.data.bytes 25 (by rw [h.size];decide)
  obtain ⟨one,two,_⟩ := TickPriorPage.read h.position
  have tag : encode 8 (0x8340c5cf9cc3b1ee : Ptr).toNat = [238,177,195,156,207,197,64,131] := by decide
  have n : (4393:Ptr).toNat = 4393 := rfl
  simp only [SvmState.readU8] at one
  unfold p at bump side sh pg v
  simp only [header,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,wr,hd,
    loadU8,loadU16,loadU32,loadU64,rawLoadU8,rawLoadU16,rawLoadU32,rawLoadU64,
    SvmStep.ok.injEq,exists_and_left,exists_eq_left,exists_eq_left',require_ok_iff,pure_ok_iff,
    Option.some.injEq,Prod.mk.injEq,true_and,
    Bool.and_eq_true,beq_iff_eq,SvmState.readU8,one,two,bump,side,id,sh,pg,v,accepts,
    GovernContract.record_iff,GovernContract.Record,GovernInput.Header,h.derivation,n,tag,and_assoc]
  exact ⟨fun ⟨w,k,b,c,d,f,g,i,j,o,z,v',u,a'⟩ => ⟨k,b,c,d,f,g.symm,w,i,j,o,z,v',u,a'⟩,
    fun ⟨k,b,c,d,f,g,w,i,j,o,z,v',u,a'⟩ => ⟨w,k,b,c,d,f,g.symm,i,j,o,z,v',u,a'⟩⟩

end Program.TickHeader
