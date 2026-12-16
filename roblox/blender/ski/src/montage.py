import sys; from PIL import Image
out=sys.argv[1]; fs=sys.argv[2:]; ims=[Image.open(f).convert("RGB") for f in fs]
w=min(i.width for i in ims); cols=min(len(ims),3); rows=(len(ims)+cols-1)//cols
sc=1.0; W=int(ims[0].width*sc); H=int(ims[0].height*sc)
m=Image.new("RGB",(W*cols,H*rows))
for k,i in enumerate(ims): m.paste(i.resize((W,H)),((k%cols)*W,(k//cols)*H))
m.save(out)
