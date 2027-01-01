import FirmImage

namespace Program.FirmInstalled
open Venue Wire
open CashAccounts CashWire FirmRule FirmReplace FirmImage
open FirmDecode (readBounds unpack fit)
open MakerInitRule (part)
variable {e : Env} {book out : Raw} {x : Bytes} {depth expected : UInt64} {lo hi : Nat}

theorem number {i n : Nat} (field : part out.data i 8 = encode 8 n) (limit : n < 2^64) :
    (word out i).toNat = n := by
  have eq : Wire.read out.data i 8 = n := (congrArg Wire.decode field).trans (roundTrip 8 n limit)
  simp only [word,eq,UInt64.toNat_ofNat',Nat.mod_eq_of_lt limit]

structure Installed (book out : Raw) (x : Bytes) (depth : UInt64) : Prop where
  length : out.data.length = 1750
  counter : (word out 114).toNat = (word book 114).toNat+1
  generation : (word out 106).toNat = (word book 106).toNat+1
  epoch : word out 122 = depth
  anchor : word out 130 = value x 32
  terms : unpack (out.data.drop 187) = unpack (x.drop 56)
  cached : FirmCached.Cached out (unpack (out.data.drop 187))
  prices : FirmInterval.Safe (unpack (out.data.drop 187)) (word out 130).toNat

theorem installed (len : book.data.length = 1750) (ok : replace e book x expected depth = some out) :
    Installed book out x depth := by
  have valid := safe ok
  obtain ⟨widthX,lo,hi,pass,allow,rfl⟩ := FirmReplace.decision.mp ok
  have f := fields (e := e) (depth := depth) (lo := lo) (hi := hi) len widthX
  have widthY : (book.data.drop 187).length = 1563 := by rw [List.length_drop,len]
  simp only [allowed,room,Bool.and_eq_true,decide_eq_true_eq,Bool.false_or] at allow
  have old := allow.2
  have ok := fit pass
  obtain ⟨_,bid,ask,_,_,limit,rfl,rfl⟩ := FirmInterval.parts ok.2.2.2
  have stored := FirmSuffix.stored (by rw [widthY];exact old) widthY pass
  have bytes := sizePayload (by rw [widthY];exact old) (by rw [widthY];exact ok.2.2.1) ok.1
  have anchor : word (image e book x depth (bid+1) (1000000000-ask)) 130 = value x 32 :=
    congrArg (fun bs => UInt64.ofNat (decode bs)) f.anchor
  refine ⟨?_,number f.sequence allow.1.2.1,number f.generation allow.1.2.2,
    UInt64.toNat_inj.mp (number f.epoch depth.toNat_lt),anchor,?_,?_,?_⟩
  · have suffixLen := congrArg List.length f.suffix
    rw [List.length_drop,bytes.1,widthY] at suffixLen
    omega
  · rw [f.suffix];exact stored.2
  · unfold FirmCached.Cached
    rw [f.suffix,stored.2,number f.lower (by omega),number f.upper (by omega)]
    exact ok.2.2.2
  · rw [f.suffix,stored.2,anchor]
    exact valid

end Program.FirmInstalled
